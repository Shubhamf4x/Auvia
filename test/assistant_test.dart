import 'dart:convert';
import 'dart:io';

import 'package:ai_life_utility/app.dart';
import 'package:ai_life_utility/data/app_state.dart';
import 'package:ai_life_utility/data/models.dart';
import 'package:ai_life_utility/services/ai/ai_engine.dart';
import 'package:ai_life_utility/services/ai/assistant.dart';
import 'package:ai_life_utility/services/ai/gemini_ai.dart';
import 'package:ai_life_utility/widgets/common.dart';
import 'package:firebase_ai/firebase_ai.dart'
    show QuotaExceeded, ServerException;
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
  group('gemini', () {
    const request = AiRequest(instructions: '', turns: []);

    Future<(Object, List<String>)> ask(
      Stream<String> Function(String model) reply,
    ) async {
      final asked = <String>[];
      try {
        final ai = GeminiAi(
          stream: (model, _) {
            asked.add(model);
            return reply(model);
          },
        );
        return (await ai.answer(request), asked);
      } on AiException catch (error) {
        return (error.reason, asked);
      }
    }

    test('joins the parts of an answer', () async {
      final (answer, asked) = await ask(
        (_) => Stream.fromIterable(['Due ', '14 Dec\n']),
      );
      expect(answer, 'Due 14 Dec');
      expect(asked, [GeminiAi.models.first]);
    });

    test('moves to the next model at a limit or an error', () async {
      final (answer, asked) = await ask(
        (model) => model == GeminiAi.models.last
            ? Stream.value('ok')
            : model == GeminiAi.models.first
            ? Stream.error(QuotaExceeded('quota'))
            : Stream.error(ServerException('retired')),
      );
      expect(answer, 'ok');
      expect(asked, GeminiAi.models);
    });

    test('says why there is no answer', () async {
      expect(
        (await ask((_) => Stream.error(QuotaExceeded('')))).$1,
        AiFailure.busy,
      );
      expect((await ask((_) => Stream.value(''))).$1, AiFailure.failed);
      final offline = await ask((_) => Stream.error(const SocketException('')));
      expect(offline.$1, AiFailure.noInternet);
      expect(offline.$2, hasLength(1));
    });
  });

  group('assistant', () {
    late _FakeEngine engine;
    late AppState state;

    setUp(() async {
      SharedPreferences.setMockInitialValues({'alu_migrated_v2': true});
      engine = _FakeEngine();
      state = AppState(ai: engine);
      await state.load();
      await state.setAiAllowed(true);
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
      await state.setAiAllowed(false);
      final result = await scan('CITY POWER\nTotal due 2,090.40\nThank you');
      expect(result.title, 'CITY POWER');
      expect(result.category, 'Bills');
      expect(result.keyInfo, ['Total due 2,090.40']);
      expect((await scan('')).keyInfo, isEmpty);

      await state.setAiAllowed(true);
      engine.reply = 'Sorry, I cannot do that.';
      expect((await scan('Hello there')).title, 'Hello there');
      engine.failure = AiFailure.failed;
      expect((await scan('Hello there')).title, 'Hello there');
    });
  });

  group('screens', () {
    Future<(AppState, _FakeEngine)> open(
      WidgetTester tester,
      String route, {
      Object? arguments,
      String language = 'en',
      bool allowed = false,
      Size size = const Size(400, 860),
      double textScale = 1,
      List<LifeItem> items = const [],
    }) async {
      SharedPreferences.setMockInitialValues({
        'alu_migrated_v2': true,
        'alu_notif_asked': true,
        'alu_lang': language,
        'alu_gemini_allowed': allowed,
        'alu_items': jsonEncode([for (final item in items) item.toJson()]),
      });
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final engine = _FakeEngine();
      final state = AppState(ai: engine);
      await tester.pumpWidget(AppRoot(state: state));
      await tester.pumpAndSettle();
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .pushNamed(route, arguments: arguments);
      await tester.pumpAndSettle();
      return (state, engine);
    }

    Future<void> tap(WidgetTester tester, String text) async {
      final button = find.text(text).last;
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    testWidgets('nothing is sent until AI is turned on', (tester) async {
      final (state, engine) = await open(tester, '/ai');
      await tap(tester, 'Which bills are due soon?');
      expect(engine.requests, isEmpty);
      await tap(tester, 'Turn on AI');
      expect(find.textContaining('Google Gemini'), findsOneWidget);
      expect(engine.requests, isEmpty);
      await tap(tester, 'Turn on AI');
      expect(find.text('It is due on 14 December.'), findsOneWidget);
      expect(engine.requests, hasLength(1));

      await tester.tap(find.byType(CircleButton).at(2));
      await tester.pumpAndSettle();
      await tap(tester, 'Turn off AI');
      expect(state.aiEngine, isNull);
    });

    testWidgets('a failed answer can be tried again', (tester) async {
      final (state, engine) = await open(tester, '/ai', allowed: true);
      engine.failure = AiFailure.busy;
      await tap(tester, 'Which bills are due soon?');
      expect(find.textContaining('limit is reached'), findsOneWidget);
      expect(state.messages, hasLength(1));
      engine.failure = null;
      await tap(tester, 'Try again');
      expect(find.text('It is due on 14 December.'), findsOneWidget);
      expect(state.messages, hasLength(2));
    });

    testWidgets('document buttons use the AI in every language', (
      tester,
    ) async {
      final (state, engine) = await open(
        tester,
        '/document',
        arguments: 'Lease',
        language: 'de',
        allowed: true,
        items: [_item('Lease', 'Notice is 60 days.')],
      );
      final button = find.byType(PrimaryButton).first;
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      final sent = engine.requests.single.turns.single.text;
      expect(sent, contains('Summarize'));
      expect(sent, contains('German'));
      expect(sent, contains('Notice is 60 days.'));
      expect(state.items.single.aiSummary, engine.reply);
    });

    for (final language in ['en', 'de', 'ar', 'ta', 'ru']) {
      testWidgets('AI consent fits a small phone ($language)', (tester) async {
        await open(
          tester,
          '/ai',
          language: language,
          size: const Size(320, 568),
          textScale: 1.4,
        );
        await tester.tap(find.byType(CircleButton).at(1));
        await tester.pumpAndSettle();
        expect(find.textContaining('Google Gemini'), findsOneWidget);
      });
    }
  });
}
