import 'dart:convert';
import 'dart:io';

import 'package:ai_life_utility/app.dart';
import 'package:ai_life_utility/data/app_state.dart';
import 'package:ai_life_utility/data/models.dart';
import 'package:ai_life_utility/services/ai/ai_engine.dart';
import 'package:ai_life_utility/services/ai/assistant.dart';
import 'package:ai_life_utility/services/ai/dahl_ai.dart';
import 'package:ai_life_utility/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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
  group('online AI', () {
    const request = AiRequest(
      instructions: 'Be brief',
      turns: [(fromUser: true, text: 'When?')],
    );
    const good =
        'data: {"choices":[{"delta":{"role":"assistant","content":null}}]}\n\n'
        'data: {"choices":[{"delta":{"content":"<think>hm"}}]}\n\n'
        'data: {"choices":[{"delta":{"content":"</think>Due "}}]}\n\n'
        'data: {"choices":[{"delta":{"content":"**14 déc**"}}]}\n\n'
        'data: {"choices":[]}\n\ndata: [DONE]\n\n';

    Future<(Object, List<http.Request>, List<String>)> ask(
      http.Response Function(int number) reply, {
      bool signedIn = true,
    }) async {
      final sent = <http.Request>[];
      final shown = <String>[];
      final ai = DahlAi(
        ({bool fresh = false}) async =>
            signedIn ? (fresh ? 'fresh' : 'token') : null,
        connect: () => MockClient((message) async {
          sent.add(message);
          return reply(sent.length);
        }),
      );
      try {
        return (await ai.answer(request, onText: shown.add), sent, shown);
      } on AiException catch (error) {
        return (error.reason, sent, shown);
      }
    }

    http.Response ok() => http.Response.bytes(utf8.encode(good), 200);

    test('streams the answer without the thinking', () async {
      final (answer, sent, shown) = await ask((_) => ok());
      expect(answer, 'Due 14 déc');
      expect(shown, ['Due', 'Due 14 déc']);
      expect(sent.single.headers['Authorization'], 'Bearer token');
      expect(jsonDecode(sent.single.body), {
        'messages': [
          {'role': 'system', 'content': 'Be brief'},
          {'role': 'user', 'content': 'When?'},
        ],
      });
    });

    test('asks again when an answer is cut off', () async {
      http.Response cut() => http.Response.bytes(
        utf8.encode(good.replaceFirst('data: [DONE]\n\n', '')),
        200,
      );
      final (answer, sent, _) = await ask(
        (number) => number == 1 ? cut() : ok(),
      );
      expect(answer, 'Due 14 déc');
      expect(sent, hasLength(2));
      expect((await ask((_) => cut())).$1, AiFailure.failed);
    });

    test('renews an old sign-in once', () async {
      final (answer, sent, _) = await ask(
        (number) => number == 1 ? http.Response('', 401) : ok(),
      );
      expect(answer, 'Due 14 déc');
      expect(sent.last.headers['Authorization'], 'Bearer fresh');
    });

    test('says why there is no answer', () async {
      Future<Object> reason(http.Response Function(int) reply) async =>
          (await ask(reply)).$1;
      expect(await reason((_) => http.Response('', 401)), AiFailure.failed);
      expect(
        await reason((_) => http.Response('', 403)),
        AiFailure.unconfirmed,
      );
      expect(await reason((_) => http.Response('', 402)), AiFailure.plan);
      expect(await reason((_) => http.Response('', 429)), AiFailure.busy);
      expect(await reason((_) => http.Response('', 503)), AiFailure.crowded);
      expect(await reason((_) => http.Response('', 500)), AiFailure.failed);
      expect(await reason((_) => http.Response('', 200)), AiFailure.failed);
      expect(
        await reason((_) => http.Response('data: {oops', 200)),
        AiFailure.failed,
      );
      expect(
        await reason((_) => throw const SocketException('')),
        AiFailure.noInternet,
      );
      expect((await ask((_) => ok(), signedIn: false)).$2, isEmpty);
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
        Assistant(state).analyze(text);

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

    test('a scan accepts only due dates that are in the text', () async {
      Future<DateTime?> due(String text, String date) async {
        engine.reply = 'Title: Permit\nCategory: Personal\nDue: $date';
        return (await scan(text)).due;
      }

      const text = 'Permit, ends on the 14th of June 2099';
      expect(await due(text, '2099-06-14'), DateTime(2099, 6, 14));
      expect(await due(text, '2099-06-15'), isNull);
      expect(await due(text, 'none'), isNull);
      expect(await due('Permit 14 June 2020', '2020-06-14'), isNull);
    });

    test('a scan never invents details without the AI', () async {
      engine.failure = AiFailure.noInternet;
      final result = await scan('CITY POWER\nTotal due 2,090.40\nThank you');
      expect(result.title, 'CITY POWER');
      expect(result.category, 'Bills');
      expect(result.keyInfo, ['Total due 2,090.40']);
      expect((await scan('')).keyInfo, isEmpty);

      engine.failure = null;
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

    testWidgets('AI answers right away', (tester) async {
      final (state, engine) = await open(tester, '/ai');
      await tap(tester, 'Which bills are due soon?');
      expect(find.text('It is due on 14 December.'), findsOneWidget);
      expect(engine.requests, hasLength(1));
      expect(state.messages, hasLength(2));
    });

    testWidgets('an answer lists points and opens its document', (
      tester,
    ) async {
      final (_, engine) = await open(
        tester,
        '/ai',
        items: [_item('Flat lease', 'Rent'), _item('Rent', 'Other')],
      );
      engine.reply = 'Coming up:\n\n- Flat lease: due 1 January\n- Parents';
      await tap(tester, 'Which bills are due soon?');
      expect(find.text('Coming up:'), findsOneWidget);
      expect(find.text('Flat lease\ndue 1 January'), findsOneWidget);
      expect(find.text('Parents'), findsOneWidget);
      expect(find.text('Rent'), findsNothing);

      final copied = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') copied.add(call.arguments);
          return null;
        },
      );
      await tester.tap(find.byTooltip('Copy'));
      await tester.pump(const Duration(seconds: 3));
      expect(copied, [
        {'text': engine.reply},
      ]);

      await tap(tester, 'Flat lease');
      expect(find.text('AI assistant'), findsNothing);
    });

    testWidgets('a reminder made in the chat links to the reminders', (
      tester,
    ) async {
      final (state, engine) = await open(tester, '/ai');
      await tester.enterText(find.byType(TextField), 'Remind me to pay rent');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(engine.requests, isEmpty);
      expect(state.reminders, hasLength(1));
      final saved = ChatMessage.fromJson(state.messages.last.toJson());
      expect(saved.action, ChatAction.reminder);
      await tap(tester, 'Reminders');
      expect(find.text('Pay rent'), findsWidgets);
    });

    testWidgets('a long chat opens at the newest message', (tester) async {
      final (state, _) = await open(tester, '/recent');
      for (var i = 0; i < 40; i++) {
        state.addMessage(
          ChatMessage(
            id: '$i',
            text: 'Message $i',
            fromUser: i.isEven,
            at: DateTime(2026),
          ),
        );
      }
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .pushNamed('/ai');
      await tester.pumpAndSettle();
      expect(find.text('Message 39').hitTestable(), findsOneWidget);
      expect(find.text('Message 0'), findsNothing);
    });

    testWidgets('a failed answer can be tried again', (tester) async {
      final (state, engine) = await open(tester, '/ai');
      engine.failure = AiFailure.busy;
      await tap(tester, 'Which bills are due soon?');
      expect(find.textContaining('limit is reached'), findsOneWidget);
      expect(state.messages, hasLength(1));
      engine.failure = null;
      await tap(tester, 'Try again');
      expect(find.text('It is due on 14 December.'), findsOneWidget);
      expect(state.messages, hasLength(2));
    });

    testWidgets('a document can be summarized in every language', (
      tester,
    ) async {
      final (state, engine) = await open(
        tester,
        '/document',
        arguments: 'Lease',
        language: 'de',
        items: [_item('Lease', 'Notice is 60 days.')],
      );
      final button = find.byType(PrimaryButton).first;
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ListTile).first);
      await tester.pumpAndSettle();
      final sent = engine.requests.single.turns.single.text;
      expect(sent, contains('Summarize'));
      expect(sent, contains('German'));
      expect(sent, contains('Notice is 60 days.'));
      expect(state.items.single.aiSummary, engine.reply);
      expect(find.text(engine.reply), findsOneWidget);
    });

    for (final language in ['en', 'de', 'ar', 'ta', 'ru']) {
      testWidgets('AI privacy text fits a small phone ($language)', (
        tester,
      ) async {
        await open(
          tester,
          '/ai',
          language: language,
          size: const Size(320, 568),
          textScale: 1.4,
        );
        await tester.tap(find.byType(CircleButton).at(1));
        await tester.pumpAndSettle();
        expect(find.textContaining('Dahl'), findsOneWidget);
      });
    }
  });
}
