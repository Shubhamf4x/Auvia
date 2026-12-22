import 'dart:convert';
import 'dart:io';

import 'package:ai_life_utility/app.dart';
import 'package:ai_life_utility/data/app_state.dart';
import 'package:ai_life_utility/data/models.dart';
import 'package:ai_life_utility/services/account_photo.dart';
import 'package:ai_life_utility/services/auth_service.dart';
import 'package:ai_life_utility/services/sync/sync_service.dart';
import 'package:ai_life_utility/services/sync/vault_api.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends AuthService {
  @override
  Account? account;

  void use(String? id, {String? photo}) {
    account = id == null
        ? null
        : Account(id: id, email: '$id@mail.com', photo: photo);
    notifyListeners();
  }

  @override
  Future<String?> idToken({bool fresh = false}) async => 'token';

  @override
  Future<void> deleteAccount() async => use(null);

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

void main() {
  const channel = MethodChannel('auvia/safe');
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, String> safe;
  String? broken;

  setUp(() {
    safe = {};
    broken = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == broken) throw PlatformException(code: 'safe');
      final arguments = call.arguments as Map;
      final name = arguments['name'] as String;
      final text = arguments['text'] as String?;
      if (call.method == 'read') return safe[name];
      text == null ? safe.remove(name) : safe[name] = text;
      return null;
    });
    addTearDown(
      () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
  });

  LifeItem item(String id) => LifeItem(
    id: id,
    type: ItemType.document,
    title: 'Lease $id',
    category: 'Home',
    content: 'Private text',
    createdAt: DateTime(2026, 12),
  );

  void remember(Map<String, Object> values) =>
      SharedPreferences.setMockInitialValues({
        'alu_migrated_v2': true,
        'alu_facts_read': true,
        'alu_notif_asked': true,
        ...values,
      });

  Future<void> settle() => pumpEventQueue(times: 200);

  test('moves readable data into encrypted storage', () async {
    remember({
      'alu_items': jsonEncode([item('1').toJson()]),
      'alu_custom_cats': 'Travel|Work',
      'alu_removed': ['item:9'],
    });
    final state = AppState(auth: _Auth()..use('sam'));
    await state.load();
    expect(state.items.single.title, 'Lease 1');
    expect(state.customCategories, ['Travel', 'Work']);
    expect(state.removed, {'item:9'});
    final plain = await SharedPreferences.getInstance();
    for (final key in plain.getKeys()) {
      expect('${plain.get(key)}', isNot(contains('Private text')));
    }
    expect(plain.containsKey('alu_items'), isFalse);
    expect(safe['alu_items.sam'], contains('Private text'));
    expect(safe.containsKey('alu_items'), isFalse);
  });

  test('every account sees only its own data', () async {
    remember({});
    final auth = _Auth()..use('sam');
    final state = AppState(auth: auth);
    await state.load();
    state
      ..addItem(item('1'))
      ..addTask('Call')
      ..addCustomCategory('Travel');
    await settle();

    auth.use(null);
    expect(state.items, isEmpty);
    await settle();
    auth.use('kim');
    await settle();
    expect(state.isOpen, isTrue);
    expect([...state.items, ...state.tasks], isEmpty);
    expect(state.customCategories, isEmpty);
    state.addItem(item('2'));
    await settle();

    auth
      ..use(null)
      ..use('sam');
    await settle();
    expect(state.items.single.id, '1');
    expect(state.tasks.single.title, 'Call');
  });

  test('notes of a deleted account wait for the same person', () async {
    remember({});
    final auth = _Auth()..use('sam');
    final state = AppState(auth: auth);
    await state.load();
    state.addItem(item('1'));
    await settle();
    await state.deleteAccount();
    expect(state.items, isEmpty);
    auth.use('new');
    await settle();
    expect(state.items, isEmpty);
    auth.use('sam');
    await settle();
    expect(state.items.single.id, '1');
  });

  test('a damaged entry does not take the others with it', () async {
    remember({
      'alu_items': jsonEncode([
        item('1').toJson(),
        {'id': 'broken'},
        {...item('3').toJson(), 'type': 99},
        item('4').toJson(),
      ]),
      'alu_tasks': '[{',
      'alu_messages': '{}',
    });
    final state = AppState();
    await state.load();
    expect(state.items.map((item) => item.id), ['1', '4']);
    state.applyRecords({
      'item:5': {'id': '5'},
      'item:6': {...item('6').toJson(), 'imagePath': '../shared_prefs/x.xml'},
      'item:4': null,
    });
    expect(state.items.map((item) => item.id), ['1', '6']);
    expect(state.items.last.imagePath, isNull);
  });

  test('nothing is lost when the phone cannot encrypt', () async {
    remember({});
    broken = 'write';
    final state = AppState();
    await state.load();
    state.addItem(item('1'));
    await settle();
    broken = null;
    final again = AppState();
    await again.load();
    expect(again.items.single.id, '1');
    expect(safe['alu_items'], contains('Private text'));
  });

  testWidgets('data that cannot be opened is kept and can be tried again', (
    tester,
  ) async {
    remember({});
    safe['alu_items'] = jsonEncode([item('1').toJson()]);
    broken = 'read';
    final state = AppState();
    await tester.pumpWidget(AppRoot(state: state));
    await tester.pumpAndSettle();
    state.addItem(item('2'));
    await tester.pumpAndSettle();
    expect(safe['alu_items'], isNot(contains('Lease 2')));
    broken = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Quick actions'), findsOneWidget);
    expect(state.items.single.id, '1');
  });

  test('a backup never continues into another account', () async {
    remember({});
    final auth = _Auth()..use('sam');
    final state = AppState(auth: auth);
    await state.load();
    state.addItem(item('1'));
    final written = <String>[];
    Map<String, dynamic>? key;
    var switchNow = false;
    final sync = SyncService(
      state,
      VaultApi(
        ({bool fresh = false}) async => 'token',
        client: MockClient((request) async {
          final owner = auth.account?.id;
          if (request.url.path.endsWith('/key')) key = jsonDecode(request.body);
          if (switchNow && request.url.path.endsWith('/changes')) {
            auth
              ..use(null)
              ..use('kim');
          }
          if (request.method == 'POST') written.add(owner!);
          return http.Response(
            jsonEncode({
              'key': key,
              'used': 0,
              'limit': 9,
              'records': [],
              'rev': 0,
              'more': false,
            }),
            200,
          );
        }),
      ),
      rounds: 10,
    );
    state.sync = sync;
    await sync.start();
    await sync.turnOn('password one');
    expect(sync.isOn, isTrue);
    expect(written, ['sam']);
    expect(safe['alu_sync.sam'], contains(key!['id']));

    state.addItem(item('2'));
    switchNow = true;
    await sync.sync();
    switchNow = false;
    await settle();
    expect(written, ['sam']);
    expect(sync.isOn, isFalse);
    expect(state.items, isEmpty);

    auth
      ..use(null)
      ..use('sam');
    await settle();
    expect(sync.isOn, isTrue);
    expect(state.items.map((item) => item.id), ['1', '2']);
    sync.dispose();
  });

  test('the profile photo is kept with the data', () async {
    final folder = await Directory.systemTemp.createTemp('auvia');
    addTearDown(() => folder.delete(recursive: true));
    final picked = File('${folder.path}/picked.jpg');
    await picked.writeAsBytes([1, 2, 3]);
    remember({'alu_avatar': picked.path});
    final state = AppState(mediaFolder: Directory('${folder.path}/media'));
    await state.load();
    expect(File(state.avatarPath!).parent.path, '${folder.path}/media');
    expect(await File(state.avatarPath!).readAsBytes(), [1, 2, 3]);
  });

  test('the Google picture becomes the profile picture', () async {
    final folder = await Directory.systemTemp.createTemp('auvia');
    addTearDown(() => folder.delete(recursive: true));
    remember({});
    final auth = _Auth();
    final asked = <String>[];
    var online = false;
    AppState open() => AppState(
      auth: auth,
      mediaFolder: Directory('${folder.path}/media'),
      fetchPhoto: (address) async {
        asked.add(address);
        return online ? Uint8List.fromList(address.codeUnits) : null;
      },
    );
    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 150));
    String shown(AppState state) => File(state.avatarPath!).readAsStringSync();

    final state = open();
    await state.load();
    auth.use('sam', photo: 'one');
    await settle();
    expect(state.avatarPath, isNull);

    online = true;
    auth.use('sam', photo: 'one');
    await settle();
    expect(shown(state), 'one');
    auth.use('sam', photo: 'one');
    await settle();
    expect(asked, ['one', 'one']);

    final first = state.avatarPath!;
    auth.use('sam', photo: 'two');
    await settle();
    expect(shown(state), 'two');
    expect(File(first).existsSync(), isFalse);

    final picked = File('${folder.path}/picked.jpg');
    await picked.writeAsString('own');
    await state.updateProfile(avatar: picked.path);
    auth.use('sam', photo: 'three');
    await settle();
    expect(shown(state), 'own');

    auth.use('kim');
    await settle();
    expect(state.avatarPath, isNull);
    auth.use('sam', photo: 'three');
    await settle();
    expect(shown(state), 'own');

    final reopened = open();
    await reopened.load();
    await settle();
    expect(shown(reopened), 'own');
  });

  test('pictures are only loaded from Google, in a good size', () {
    expect(
      googlePhoto('https://lh3.googleusercontent.com/a/Ab_1=s96-c').toString(),
      'https://lh3.googleusercontent.com/a/Ab_1=s400-c',
    );
    expect(googlePhoto('http://lh3.googleusercontent.com/a'), isNull);
    expect(googlePhoto('https://googleusercontent.com.evil.com/a'), isNull);
  });

  test('a picture that is too large or no picture is not kept', () async {
    Future<int?> load(int size, String type) async => (await fetchGooglePhoto(
      'https://lh3.googleusercontent.com/a',
      connect: () => MockClient(
        (_) async => http.Response.bytes(
          Uint8List(size),
          200,
          headers: {'content-type': type},
        ),
      ),
    ))?.length;
    expect(await load(1000, 'image/jpeg'), 1000);
    expect(await load(6 * 1024 * 1024, 'image/jpeg'), isNull);
    expect(await load(1000, 'text/html'), isNull);
  });
}
