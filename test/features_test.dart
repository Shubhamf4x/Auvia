import 'dart:convert';
import 'dart:io';

import 'package:ai_life_utility/app.dart';
import 'package:ai_life_utility/core/fmt.dart';
import 'package:ai_life_utility/data/app_state.dart';
import 'package:ai_life_utility/data/models.dart';
import 'package:ai_life_utility/features/library/facts.dart';
import 'package:ai_life_utility/services/convert/converter.dart';
import 'package:ai_life_utility/services/document_import.dart';
import 'package:ai_life_utility/services/phone_link.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const phone = MethodChannel('auvia/phone');
  late Directory root;

  setUpAll(() async {
    root = Directory.systemTemp.createTempSync('auvia_features');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => root.path,
    );
    final manrope = FontLoader('Manrope')
      ..addFont(rootBundle.load('assets/fonts/Manrope-Regular.ttf'));
    await manrope.load();
  });
  tearDownAll(() {
    try {
      root.deleteSync(recursive: true);
    } on FileSystemException {
      return;
    }
  });

  final now = DateTime.now();
  LifeItem bill(
    String id,
    double? amount, {
    DateTime? on,
    DateTime? due,
    String content = '',
    String currency = '₹',
  }) => LifeItem(
    id: id,
    type: ItemType.receipt,
    title: 'Bill $id',
    category: 'Bills',
    content: content,
    amount: amount,
    currency: amount == null ? null : currency,
    spentOn: on,
    due: due,
    createdAt: now,
  );

  Future<AppState> state({
    List<LifeItem> items = const [],
    List<Reminder> reminders = const [],
  }) async {
    SharedPreferences.setMockInitialValues({
      'alu_migrated_v2': true,
      'alu_notif_asked': true,
      'alu_items': jsonEncode([for (final item in items) item.toJson()]),
      'alu_reminders': jsonEncode([
        for (final reminder in reminders) reminder.toJson(),
      ]),
    });
    return AppState();
  }

  Future<void> open(WidgetTester tester, AppState state, String route) async {
    await tester.pumpWidget(AppRoot(state: state));
    await tester.pumpAndSettle();
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .pushNamed(route, arguments: route == '/document' ? '1' : null);
    await tester.pumpAndSettle();
  }

  test('money is easy to read', () {
    expect(Fmt.money(1234567.5, r'$'), r'$1,234,567.50');
    expect(Fmt.money(1234567.5, '₹'), '₹12,34,567.50');
    expect(Fmt.money(999, '₹'), '₹999');
    expect(Fmt.money(45000, 'Rp'), 'Rp 45,000');
    expect(Fmt.money(12, null), '12');
  });

  test('older documents get their amounts and due dates once', () async {
    final app = await state(
      items: [bill('1', null, content: 'Total ₹250.00\nDue 14 June 2099')],
    );
    await app.load();
    expect(app.items.single.amount, 250);
    expect(app.items.single.currency, '₹');
    expect(app.items.single.due, DateTime(2099, 6, 14));
    app.items.single.amount = null;
    app.updateItem(app.items.single);
    final again = AppState();
    await again.load();
    expect(again.items.single.amount, isNull);
  });

  test('the phone gets reminders, tasks and widget colours', () async {
    final app = await state();
    await app.load();
    app
      ..addReminder('Pay', DateTime(2099), repeat: RepeatMode.monthly)
      ..addTask('Call Sam');
    final sent = jsonDecode(PhoneLink.agenda(app)) as Map<String, dynamic>;
    final reminder = (sent['reminders'] as List).single;
    expect(reminder['title'], 'Pay');
    expect(reminder['repeat'], 'monthly');
    expect(reminder['at'], DateTime(2099).millisecondsSinceEpoch);
    expect((sent['tasks'] as List).single, {'title': 'Call Sam', 'due': 0});
    expect(sent['widget']['title'], 'Today');
    app.setLang('es');
    expect(jsonDecode(PhoneLink.agenda(app))['widget']['title'], 'Hoy');
  });

  test('only open tasks with a time ahead alert the phone', () async {
    final app = await state();
    await app.load();
    final due = DateTime.now().add(const Duration(hours: 1));
    app
      ..addTask('No date')
      ..addTask('Over', due: due.subtract(const Duration(days: 1)))
      ..addTask('Call Sam', due: due);
    List<dynamic> alerts() =>
        jsonDecode(PhoneLink.agenda(app))['reminders'] as List;
    final task = app.tasks.firstWhere((task) => task.title == 'Call Sam');
    expect(alerts(), [
      {
        'id': 'task:${task.id}',
        'title': 'Call Sam',
        'at': due.millisecondsSinceEpoch,
        'repeat': 'never',
        'task': true,
      },
    ]);
    app.toggleTask(task);
    expect(alerts(), isEmpty);
  });

  testWidgets('a reminder in the past is not saved', (tester) async {
    final app = await state();
    await open(tester, app, '/reminder-new');
    expect(find.text('Weekly'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Pay rent');
    await tester.tap(find.text('Today'));
    await tester.tap(find.text('Save reminder'));
    await tester.pumpAndSettle();
    expect(app.reminders.single.when.isAfter(DateTime.now()), isTrue);
  });

  test('reminds the day before, or as soon as it still can', () {
    final due = DateTime(2027, 1, 10);
    DateTime at(DateTime now) => DocumentFactsCard.reminderTime(due, now);
    expect(at(DateTime(2027, 1, 2)), DateTime(2027, 1, 9, 9));
    expect(at(DateTime(2027, 1, 9, 10)), DateTime(2027, 1, 10, 9));
    expect(at(DateTime(2027, 1, 10, 9)), DateTime(2027, 1, 10, 10));
  });

  testWidgets('a bill offers a reminder and its amount can be changed', (
    tester,
  ) async {
    final app = await state(
      items: [bill('1', 250, due: DateTime(now.year, now.month, now.day + 9))],
    );
    await open(tester, app, '/document');
    final offer = find.text('Remind me the day before');
    await tester.scrollUntilVisible(
      offer,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(offer);
    await tester.pumpAndSettle();
    await tester.tap(offer);
    await tester.pumpAndSettle();
    final reminder = app.reminders.single;
    expect(reminder.itemId, '1');
    expect(reminder.when, DateTime(now.year, now.month, now.day + 8, 9));
    expect(offer, findsNothing);

    await tester.tap(find.text('₹250'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '1,300.50');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.items.single.amount, 1300.5);
    expect(app.items.single.currency, '₹');

    app.deleteItem('1');
    expect(app.reminders, isEmpty);
    await tester.pumpAndSettle();
  });

  testWidgets('spending adds up each month and currency', (tester) async {
    final last = DateTime(now.year, now.month - 1, 5);
    final app = await state(
      items: [
        bill('1', 250),
        bill('2', 100.5),
        bill('3', 70, on: last),
        bill('4', 9, currency: '€'),
      ],
    );
    await open(tester, app, '/spending');
    expect(find.text('₹350.50'), findsWidgets);
    await tester.tap(
      find.bySemanticsLabel('${Fmt.fullMonths[last.month - 1]}, ₹70'),
    );
    await tester.pumpAndSettle();
    expect(find.text('₹70'), findsWidgets);
    expect(find.text('Bill 1'), findsNothing);
    await tester.tap(find.text('€'));
    await tester.pumpAndSettle();
    expect(find.text('€0'), findsOneWidget);
  });

  testWidgets('spending explains itself while empty', (tester) async {
    await open(tester, await state(), '/spending');
    expect(find.textContaining('Scan a receipt or bill'), findsOneWidget);
  });

  testWidgets('reminders show the next time, past ones and blocked alerts', (
    tester,
  ) async {
    final calls = <String>[];
    var allowed = true;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, (
      call,
    ) async {
      calls.add(call.method);
      return switch (call.method) {
        'alerts' => {'allowed': allowed, 'onTime': false},
        _ => null,
      };
    });
    addTearDown(
      () =>
          binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, null),
    );
    Reminder reminder(String title, RepeatMode repeat) => Reminder(
      id: title,
      title: title,
      when: DateTime(2020, 1, 1, 9),
      repeat: repeat,
      createdAt: now,
    );
    final app = await state(
      reminders: [
        reminder('Rent', RepeatMode.monthly),
        reminder('Old call', RepeatMode.never),
      ],
    );
    await open(tester, app, '/reminders-page');
    expect(find.text('Earlier'), findsOneWidget);
    expect(find.textContaining('1 Jan 2020'), findsOneWidget);
    expect(find.textContaining('may arrive a few minutes'), findsOneWidget);
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(calls, containsAll(['agenda', 'route', 'allowOnTime']));

    allowed = false;
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.textContaining('Notifications are off'), findsOneWidget);
  });

  testWidgets('a notification or the widget opens its page', (tester) async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      phone,
      (call) async => call.method == 'route' ? '/tasks-page' : null,
    );
    addTearDown(
      () =>
          binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, null),
    );
    await tester.pumpWidget(AppRoot(state: await state()));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Library'), findsNothing);
    await binding.defaultBinaryMessenger.handlePlatformMessage(
      phone.name,
      phone.codec.encodeMethodCall(const MethodCall('open', '/reminders-page')),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.text('No reminders'), findsOneWidget);
  });

  test('a PDF is read, photographed pages included', () async {
    SharedPreferences.setMockInitialValues({'alu_migrated_v2': true});
    final app = AppState(mediaFolder: Directory('${root.path}/media'));
    await app.load();
    final text = File('${root.path}/letter.txt')
      ..writeAsStringSync('Rent agreement for the flat\nTotal due 640.00 EUR');
    final made = await Converter(
      files: [SourceFile(text.path, 'letter.txt')],
      target: ConvertTarget.pdf,
    ).run();
    final read = <String>[];
    final import = DocumentImport(
      app,
      readText: (path, _) async {
        read.add(path);
        return 'words from the picture';
      },
    );
    final document = await import.pdf(made.files.single.path);
    expect(document.analysis.extractedText, contains('Rent agreement'));
    expect(read, isEmpty);
    expect(File(document.imagePath!).lengthSync(), greaterThan(1000));
    expect(File(document.filePath!).existsSync(), isTrue);

    final photo = await Converter(
      files: [SourceFile(document.imagePath!, 'photo.jpg')],
      target: ConvertTarget.pdf,
    ).run();
    final scanned = await import.pdf(photo.files.single.path);
    expect(scanned.analysis.extractedText, 'words from the picture');
    expect(read, hasLength(1));

    final broken = File('${root.path}/broken.pdf')..writeAsStringSync('nope');
    await expectLater(
      import.pdf(broken.path),
      throwsA(isA<ConvertException>()),
    );

    final pages = await import.images([
      document.imagePath!,
      document.imagePath!,
    ], pdf: photo.files.single.path);
    expect(pages.filePath, isNotNull);
    expect(
      pages.analysis.extractedText,
      'words from the picture\n\nwords from the picture',
    );
  });
}
