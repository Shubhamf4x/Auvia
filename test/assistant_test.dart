import 'dart:convert';

import 'package:ai_life_utility/app.dart';
import 'package:ai_life_utility/data/app_state.dart';
import 'package:ai_life_utility/data/models.dart';
import 'package:ai_life_utility/services/ai/ai_engine.dart';
import 'package:ai_life_utility/services/ai/assistant.dart';
import 'package:ai_life_utility/services/ai/phone_ai.dart';
import 'package:ai_life_utility/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeEngine implements AiEngine {
  String reply = 'It is due on 14 December.';
  AiFailure? failure;
  final requests = <AiRequest>[];

  @override
  int get promptBudget => 2400;

  @override
  Future<String> answer(
    AiRequest request, {
    void Function(String text)? onText,
  }) async {
    requests.add(request);
    if (failure case final failure?) throw AiException(failure);
    onText?.call(reply);
    return reply;
  }
}

class _FakePhone extends PhoneAi {
  final engine = _FakeEngine();

  @override
  PhoneAiStatus status = PhoneAiStatus.missing;
  @override
  int progress = 0;
  @override
  int get downloadBytes => 487000000;
  @override
  bool get downloadFailed => false;
  @override
  int get promptBudget => engine.promptBudget;

  void change(PhoneAiStatus next, [int percent = 0]) {
    status = next;
    progress = percent;
    notifyListeners();
  }

  @override
  Future<void> start() async {}
  @override
  Future<void> download() async => change(PhoneAiStatus.downloading, 40);
  @override
  void cancelDownload() => change(PhoneAiStatus.missing);
  @override
  Future<void> remove() async => change(PhoneAiStatus.missing);
  @override
  Future<String> answer(
    AiRequest request, {
    void Function(String text)? onText,
  }) => engine.answer(request, onText: onText);
}

LifeItem _item(String title, String content, {String category = 'Bills'}) =>
    LifeItem(
      id: title,
      type: ItemType.document,
      title: title,
      category: category,
      content: content,
      createdAt: DateTime(2026, 12, 1),
    );

void main() {
  test('hides the thinking of the model', () {
    expect(withoutThinking('<think>hm</think> Hello '), 'Hello');
    expect(withoutThinking('<think>still'), isEmpty);
    expect(withoutThinking(' Hello '), 'Hello');
  });

  group('assistant', () {
    late _FakePhone phone;
    late _FakeEngine engine;
    late AppState state;

    setUp(() async {
      SharedPreferences.setMockInitialValues({'alu_migrated_v2': true});
      phone = _FakePhone()..status = PhoneAiStatus.ready;
      engine = phone.engine;
      state = AppState(phoneAi: phone);
      await state.load();
    });

    test('sends the text of the matching document', () async {
      state
        ..addItem(_item('Lease', 'Rent is 18,500. Notice is 60 days.'))
        ..addItem(_item('Electricity bill', 'Total due 2,090.40 by 14 Dec'));
      await Assistant(state).chat('When is my electricity bill due?');
      final sent = engine.requests.single.instructions;
      expect(sent, contains('2,090.40'));
      expect(sent, isNot(contains('18,500')));
    });

    test('keeps long documents within the limit and finds the right part', () {
      final long =
          '${'Filler words here. ' * 900}'
          'The warranty ends on 3 May 2029. ${'More filler text. ' * 900}';
      final context = Assistant.documentContext(
        [for (var i = 0; i < 60; i++) _item('Manual $i', long)],
        'When does the warranty end?',
        2000,
      );
      expect(context, contains('3 May 2029'));
      expect(estimateTokens(context), lessThan(2150));
    });

    test('finds the newest document that has text', () {
      expect(Assistant(state).newestDocument, isNull);
      final older = _item('Lease', 'Rent');
      state
        ..addItem(older)
        ..addItem(
          LifeItem(
            id: 'p',
            type: ItemType.document,
            title: 'Photo',
            category: 'Personal',
            content: '',
            createdAt: DateTime(2027),
          ),
        );
      expect(Assistant(state).newestDocument, older);
    });

    test('creates reminders and tasks only when told to', () async {
      final assistant = Assistant(state);
      final reminder = await assistant.chat('Remind me to pay Rent tomorrow');
      expect(reminder.reminder!.title, 'Pay Rent');
      expect((await assistant.chat('Add task call Sam')).task, 'Call Sam');
      expect(engine.requests, isEmpty);

      final question = await assistant.chat('Show the reminder for rent');
      expect(question.reminder, isNull);
      expect(engine.requests, hasLength(1));
    });

    test('reads reminder days and times', () {
      DateTime when(String text) =>
          Assistant.parseReminder(text, from: DateTime(2026, 12, 21, 10)).when;
      expect(when('call at 5:30 pm'), DateTime(2026, 12, 21, 17, 30));
      expect(when('call at 8 am'), DateTime(2026, 12, 22, 8));
      expect(when('call on friday'), DateTime(2026, 12, 25, 9));
      expect(when('call on monday at 12 am'), DateTime(2026, 12, 28));
      expect(when('call'), DateTime(2026, 12, 22, 9));
    });

    Future<ScanAnalysis> scan(String text) =>
        Assistant(state, readText: (_, _) async => text).scan('a.jpg');

    test('a scan keeps the real text and uses the AI title', () async {
      engine.reply =
          '**Title:** Power bill\nCategory: Work\n- Fact: Due 14 Dec\n'
          'Fact: Total 2090.40\nFact: Total 999.00';
      final result = await scan('CITY POWER bill\nTotal 2,090.40 due 14 Dec');
      expect(result.title, 'Power bill');
      expect(result.category, 'Bills');
      expect(result.keyInfo, ['Due 14 Dec', 'Total 2090.40']);
      expect(
        result.extractedText,
        'CITY POWER bill\nTotal 2,090.40 due 14 Dec',
      );
    });

    test('a scan never invents details without the AI', () async {
      phone.change(PhoneAiStatus.missing);
      final result = await scan('CITY POWER\nTotal due 2,090.40\nThank you');
      expect(result.title, 'CITY POWER');
      expect(result.category, 'Bills');
      expect(result.keyInfo, ['Total due 2,090.40']);
      expect((await scan('')).keyInfo, isEmpty);

      phone.change(PhoneAiStatus.ready);
      engine.reply = 'Sorry, I cannot do that.';
      expect((await scan('Hello there')).title, 'Hello there');
      engine.failure = AiFailure.failed;
      expect((await scan('Hello there')).title, 'Hello there');
    });
  });

  group('screens', () {
    Future<(AppState, _FakePhone)> open(
      WidgetTester tester,
      String route, {
      Object? arguments,
      String language = 'en',
      Size size = const Size(400, 860),
      double textScale = 1,
      List<LifeItem> items = const [],
    }) async {
      SharedPreferences.setMockInitialValues({
        'alu_migrated_v2': true,
        'alu_notif_asked': true,
        'alu_lang': language,
        'alu_items': jsonEncode([for (final item in items) item.toJson()]),
      });
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final phone = _FakePhone();
      final state = AppState(phoneAi: phone);
      await tester.pumpWidget(AppRoot(state: state));
      await tester.pumpAndSettle();
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .pushNamed(route, arguments: arguments);
      await tester.pumpAndSettle();
      return (state, phone);
    }

    Future<void> tap(WidgetTester tester, String text) async {
      final button = find.text(text).last;
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    testWidgets('the first question offers the download, then answers', (
      tester,
    ) async {
      final (_, phone) = await open(tester, '/ai');
      await tap(tester, 'Which bills are due soon?');
      expect(phone.engine.requests, isEmpty);
      await tap(tester, 'Set up AI');
      await tap(tester, 'Download · 487 MB');
      phone.change(PhoneAiStatus.ready);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('It is due on 14 December.'), findsOneWidget);
      expect(phone.engine.requests, hasLength(1));
    });

    testWidgets('a failed answer can be tried again', (tester) async {
      final (state, phone) = await open(tester, '/ai');
      phone.change(PhoneAiStatus.ready);
      phone.engine.failure = AiFailure.failed;
      await tester.pumpAndSettle();
      await tap(tester, 'Which bills are due soon?');
      expect(state.messages, hasLength(1));
      phone.engine.failure = null;
      await tap(tester, 'Try again');
      expect(find.text('It is due on 14 December.'), findsOneWidget);
      expect(state.messages, hasLength(2));
    });

    testWidgets('the phone AI downloads, cancels and is removed', (
      tester,
    ) async {
      final (_, phone) = await open(tester, '/ai');
      await tap(tester, 'Set up AI');
      await tap(tester, 'Download · 487 MB');
      await tap(tester, 'Cancel · 40%');
      expect(phone.status, PhoneAiStatus.missing);
      phone.change(PhoneAiStatus.ready);
      await tester.pumpAndSettle();
      expect(find.text('Ready'), findsOneWidget);
      await tap(tester, 'Remove');
      expect(phone.status, PhoneAiStatus.missing);
      phone.change(PhoneAiStatus.unsupported);
      await tester.pumpAndSettle();
      expect(find.textContaining('Needs Android 11'), findsOneWidget);
      phone.change(PhoneAiStatus.crashed);
      await tester.pumpAndSettle();
      expect(find.textContaining('stopped unexpectedly'), findsOneWidget);
      await tap(tester, 'Remove');
      expect(phone.status, PhoneAiStatus.missing);
    });

    testWidgets('document buttons use the AI in every language', (
      tester,
    ) async {
      final (state, phone) = await open(
        tester,
        '/document',
        arguments: 'Lease',
        language: 'de',
        items: [_item('Lease', 'Notice is 60 days.')],
      );
      phone.change(PhoneAiStatus.ready);
      await tester.pumpAndSettle();
      final button = find.byType(PrimaryButton).first;
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      final sent = phone.engine.requests.single.turns.single.text;
      expect(sent, contains('Summarize'));
      expect(sent, contains('German'));
      expect(sent, contains('Notice is 60 days.'));
      expect(state.items.single.aiSummary, phone.engine.reply);
    });

    for (final language in ['en', 'de', 'ar', 'ta', 'ru']) {
      testWidgets('AI setup fits a small phone ($language)', (tester) async {
        final (_, phone) = await open(
          tester,
          '/ai',
          language: language,
          size: const Size(320, 568),
          textScale: 1.4,
        );
        await tester.tap(find.byType(CircleButton).at(1));
        await tester.pumpAndSettle();
        expect(find.textContaining('487 MB'), findsWidgets);
        for (final status in PhoneAiStatus.values) {
          phone.change(status, 40);
          await tester.pumpAndSettle();
        }
      });
    }
  });
}
