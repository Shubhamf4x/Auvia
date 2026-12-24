import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ai_life_utility/app.dart';
import 'package:ai_life_utility/data/app_state.dart';
import 'package:ai_life_utility/data/models.dart';
import 'package:ai_life_utility/services/auth_service.dart';
import 'package:ai_life_utility/services/sync/sync_service.dart';
import 'package:ai_life_utility/services/sync/vault_api.dart';
import 'package:ai_life_utility/services/sync/vault_crypto.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends AuthService {
  @override
  Account? account = const Account(id: 'sam@mail.com', email: 'sam@mail.com');

  @override
  Future<String?> idToken({bool fresh = false}) async => 'token';

  @override
  Future<void> deleteAccount() async => account = null;

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _Server {
  Map<String, dynamic>? key;
  int rev = 0;
  int? refuse;
  int failures = 0;
  bool readOnly = false;
  int room = 1000;
  final records = <String, (int, String?)>{};
  final files = <String, Uint8List>{};

  http.Response _json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status);

  Future<http.Response> handle(http.Request request) async {
    if (refuse != null) return _json({}, refuse!);
    if (failures > 0) {
      failures--;
      return _json({}, 500);
    }
    if (readOnly && request.method != 'GET') return _json({}, 402);
    final [_, ...path] = request.url.pathSegments;
    if (path.isEmpty) {
      if (request.method == 'DELETE') {
        key = null;
        records.clear();
        files.clear();
      }
      return _json({'key': key, 'used': 0, 'limit': 100});
    }
    if (path.first == 'key') {
      key = jsonDecode(request.body);
      return _json({});
    }
    if (request.headers['X-Vault-Key'] != key?['id']) return _json({}, 409);
    switch ((request.method, path)) {
      case ('GET', ['changes']):
        final since = int.parse(request.url.queryParameters['since']!);
        final fresh = [
          for (final MapEntry(:key, :value) in records.entries)
            if (value.$1 > since) (key, value),
        ]..sort((a, b) => a.$2.$1.compareTo(b.$2.$1));
        final page = fresh.take(2).toList();
        return _json({
          'records': [
            for (final (id, (_, data)) in page) {'id': id, 'data': data},
          ],
          'rev': page.isEmpty ? since : page.last.$2.$1,
          'more': fresh.length > 2,
        });
      case ('POST', ['records']):
        final sent = jsonDecode(request.body)['records'] as List;
        final growth = sent.where((record) => record['data'] != null).length;
        final kept = records.values.where((record) => record.$2 != null).length;
        if (growth > 0 && kept + growth > room) return _json({}, 413);
        for (final record in sent) {
          records[record['id']] = (++rev, record['data']);
        }
        return _json({});
      case ('PUT', ['files', final name, final part]):
        files['$name/$part'] = request.bodyBytes;
        return _json({});
      case ('GET', ['files', final name, final part]):
        final file = files['$name/$part'];
        return file == null ? _json({}, 404) : http.Response.bytes(file, 200);
      case ('DELETE', ['files', final name]):
        files.removeWhere((key, _) => key.startsWith('$name/'));
        return _json({});
    }
    return _json({}, 404);
  }
}

class _Phone {
  final AppState state;
  final SyncService sync;
  final Directory folder;
  _Phone(this.state, this.sync, this.folder);
}

void main() {
  late _Server server;
  late Directory temp;

  setUp(() async {
    server = _Server();
    temp = await Directory.systemTemp.createTemp('auvia');
  });
  tearDown(() => temp.delete(recursive: true));

  Future<_Phone> phone(String name) async {
    SharedPreferences.setMockInitialValues({});
    final folder = Directory('${temp.path}/$name');
    await folder.create();
    final state = AppState(auth: _Auth(), mediaFolder: folder);
    await state.load();
    final sync = SyncService(
      state,
      VaultApi(
        ({bool fresh = false}) async => 'token',
        client: MockClient(server.handle),
      ),
      rounds: 10,
    );
    await sync.start();
    addTearDown(sync.dispose);
    return _Phone(state, sync, folder);
  }

  LifeItem item(String id, {String? image, String content = 'Secret text'}) =>
      LifeItem(
        id: id,
        type: ItemType.receipt,
        title: 'Bill $id',
        category: 'Bills',
        content: content,
        imagePath: image,
        due: DateTime(2027, 1, 2),
        amount: 12.5,
        createdAt: DateTime(2026, 12),
      );

  test('a backup can be restored after the plan has ended', () async {
    final old = await phone('old');
    final photo = File('${old.folder.path}/photo.jpg');
    await photo.writeAsBytes([1, 2, 3]);
    old.state.addItem(item('one', image: photo.path));
    await old.sync.turnOn('password');
    expect(old.sync.failure, isNull);

    final fresh = await phone('fresh');
    fresh.state.addItem(item('two'));
    server.readOnly = true;
    await fresh.sync.turnOn('password');
    expect(fresh.sync.failure, VaultFailure.plan);
    expect(fresh.state.items.map((item) => item.id), contains('one'));
    expect(File('${fresh.folder.path}/photo.jpg').existsSync(), isTrue);
  });

  test('locks the key with the password', () async {
    final key = VaultKey.create();
    final saved = jsonDecode(
      jsonEncode(await key.lock('secret words', rounds: 10)),
    ) as Map<String, dynamic>;
    expect((await VaultKey.unlock(saved, 'secret words')).bytes, key.bytes);
    await expectLater(
      VaultKey.unlock(saved, 'other'),
      throwsA(isA<WrongPassword>()),
    );
    final sealed = await key.seal('a', [1, 2, 3]);
    expect(await key.open('a', sealed), [1, 2, 3]);
    await expectLater(key.open('b', sealed), throwsA(anything));
    expect(await key.seal('a', [1, 2, 3]), isNot(sealed));
  });

  test('brings everything to another phone, encrypted on the way', () async {
    final a = await phone('a');
    final picture = Uint8List.fromList(
      List.generate(2500000, (i) => i * 7 % 256),
    );
    final file = File('${a.folder.path}/1.jpg');
    await file.writeAsBytes(picture);
    a.state
      ..addItem(item('1', image: '${a.folder.path}/1.jpg'))
      ..addTask('Call Sam')
      ..addReminder('Pay', DateTime(2027), itemId: '1')
      ..addCustomCategory('Travel');
    await a.sync.turnOn('password one');
    expect(a.sync.failure, isNull);
    expect(server.records, hasLength(4));
    for (final (_, data) in server.records.values) {
      expect(latin1.decode(base64.decode(data!)), isNot(contains('Secret')));
    }

    final b = await phone('b');
    b.state.addCustomCategory('Work');
    await expectLater(
      b.sync.turnOn('wrong password'),
      throwsA(isA<WrongPassword>()),
    );
    expect(b.sync.isOn, isFalse);
    await b.sync.turnOn('password one');
    expect(b.sync.failure, isNull);
    final copy = b.state.items.single;
    expect(copy.content, 'Secret text');
    expect(copy.due, DateTime(2027, 1, 2));
    expect(await File(copy.imagePath!).readAsBytes(), picture);
    expect(File(copy.imagePath!).parent.path, b.folder.path);
    expect(b.state.tasks.single.title, 'Call Sam');
    expect(b.state.reminders.single.itemId, '1');
    expect(b.state.customCategories, unorderedEquals(['Work', 'Travel']));

    await a.sync.sync();
    expect(a.state.customCategories, unorderedEquals(['Work', 'Travel']));
  });

  test('sends edits and deletions both ways', () async {
    final a = await phone('a');
    await File('${a.folder.path}/1.jpg').writeAsBytes([1, 2, 3]);
    a.state
      ..addItem(item('1', image: '${a.folder.path}/1.jpg'))
      ..addItem(item('2'))
      ..addTask('Call');
    await a.sync.turnOn('password one');
    final b = await phone('b');
    await b.sync.turnOn('password one');
    final before = server.rev;
    await b.sync.sync();
    await a.sync.sync();
    expect(server.rev, before);

    b.state.toggleTask(b.state.tasks.single);
    b.state.deleteItem('1');
    await b.sync.sync();
    await a.sync.sync();
    expect(a.state.tasks.single.done, isTrue);
    expect(a.state.items.map((i) => i.id), ['2']);
    expect(server.files, isEmpty);
    expect(b.state.removed, isEmpty);

    a.state.items.single.title = 'From A';
    a.state.updateItem(a.state.items.single);
    b.state.items.single.title = 'From B';
    b.state.updateItem(b.state.items.single);
    await a.sync.sync();
    await b.sync.sync();
    await a.sync.sync();
    expect(a.state.items.single.title, b.state.items.single.title);

    a.state.toggleImportant(a.state.items.single);
    b.state.deleteItem('2');
    await b.sync.sync();
    await a.sync.sync();
    await b.sync.sync();
    expect(b.state.items.single.important, isTrue);
  });

  test('lost data on the phone never deletes the backup', () async {
    final a = await phone('a');
    a.state.addItem(item('1'));
    await a.sync.turnOn('password one');
    a.state.items.clear();
    await a.sync.sync();
    expect(a.state.items.single.id, '1');
    expect(server.records['item:1']!.$2, isNotNull);
  });

  test('deleting files makes room in a full backup', () async {
    server.room = 3;
    final a = await phone('a');
    a.state
      ..addItem(item('1'))
      ..addItem(item('2'));
    await a.sync.turnOn('password one');
    expect(a.sync.failure, isNull);
    a.state
      ..addItem(item('3'))
      ..deleteItem('1');
    await a.sync.sync();
    expect(a.sync.failure, isNull);
    expect(server.records['item:1']!.$2, isNull);
    expect(server.records['item:3']!.$2, isNotNull);
  });

  testWidgets('the backup page turns backup on and off', (tester) async {
    SharedPreferences.setMockInitialValues({'alu_notif_asked': true});
    final state = AppState(auth: _Auth());
    state.sync = SyncService(
      state,
      VaultApi(
        ({bool fresh = false}) async => 'token',
        client: MockClient(server.handle),
      ),
      rounds: 10,
    );
    await tester.pumpWidget(AppRoot(state: state));
    await tester.pumpAndSettle();
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .pushNamed('/backup');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'short');
    await tester.tap(find.text('Turn on backup'));
    await tester.pumpAndSettle();
    expect(find.text('Use at least 8 characters.'), findsOneWidget);

    Future<void> work(bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    await tester.enterText(find.byType(TextField), 'password one');
    await tester.tap(find.text('Turn on backup'));
    await work(() => state.sync!.lastBackup != null);
    expect(find.text('Last backup'), findsOneWidget);
    expect(server.key, isNotNull);

    await tester.tap(find.text('Turn off on this phone'));
    await tester.pumpAndSettle();
    expect(find.textContaining('You already have a backup'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'wrong password');
    await tester.tap(find.text('Restore backup'));
    await work(
      () => find.textContaining('does not match').evaluate().isNotEmpty,
    );
    expect(state.sync!.isOn, isFalse);

    await tester.tap(find.text('Delete online backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(server.key, isNull);
    expect(find.text('Turn on backup'), findsOneWidget);
  });

  test('explains problems and stops when the backup is replaced', () async {
    final a = await phone('a');
    a.state.addItem(item('1'));
    await a.sync.turnOn('password one');
    server.refuse = 413;
    await a.sync.sync();
    expect(a.sync.failure, VaultFailure.full);
    expect(a.sync.isOn, isTrue);
    server
      ..refuse = null
      ..key = {'id': 'other'};
    await a.sync.sync();
    expect(a.sync.failure, VaultFailure.replaced);
    expect(a.sync.isOn, isFalse);
    expect(a.state.items, hasLength(1));
  });

  test('a backup is deleted with the account even when a try fails', () async {
    final a = await phone('a');
    a.state
      ..sync = a.sync
      ..addItem(item('1'));
    await a.sync.turnOn('password one');
    server.failures = 1;
    await a.state.deleteAccount();
    expect(server.key, isNull);
  });

  test('deleting the account deletes the backup', () async {
    final a = await phone('a');
    a.state
      ..sync = a.sync
      ..addItem(item('1'));
    await a.sync.turnOn('password one');
    await a.state.deleteAccount();
    expect(server.records, isEmpty);
    expect(server.key, isNull);
    expect(a.state.items, hasLength(1));
  });

  test('nothing is sent before backup is turned on', () async {
    final a = await phone('a');
    a.state.addItem(item('1'));
    await a.sync.sync();
    expect(server.rev, 0);
  });

  test('repeating reminders know their next time', () {
    Reminder reminder(DateTime when, RepeatMode repeat) => Reminder(
      id: '1',
      title: 'Pay',
      when: when,
      repeat: repeat,
      createdAt: when,
    );
    final now = DateTime(2027, 2, 10, 12);
    DateTime? next(DateTime when, RepeatMode repeat) =>
        reminder(when, repeat).next(now);
    expect(next(DateTime(2027, 2, 9), RepeatMode.never), isNull);
    expect(
      next(DateTime(2027, 2, 1, 9), RepeatMode.daily),
      DateTime(2027, 2, 11, 9),
    );
    expect(
      next(DateTime(2027, 2, 3, 13), RepeatMode.weekly),
      DateTime(2027, 2, 10, 13),
    );
    expect(
      next(DateTime(2026, 12, 31, 9), RepeatMode.monthly),
      DateTime(2027, 2, 28, 9),
    );
  });
}
