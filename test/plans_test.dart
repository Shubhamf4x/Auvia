import 'dart:async';
import 'dart:convert';

import 'package:ai_life_utility/app.dart';
import 'package:ai_life_utility/core/l10n.dart';
import 'package:ai_life_utility/data/app_state.dart';
import 'package:ai_life_utility/services/auth_service.dart';
import 'package:ai_life_utility/services/plans/plan.dart';
import 'package:ai_life_utility/services/plans/plan_service.dart';
import 'package:ai_life_utility/services/plans/play_shop.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends AuthService {
  @override
  Account? account = const Account(id: 'sam', email: 'sam@mail.com');

  void change(String id) {
    account = Account(id: id, email: '$id@mail.com');
    notifyListeners();
  }

  @override
  Future<String?> idToken({bool fresh = false}) async => account?.id;

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _Shop implements Shop {
  final _updates = StreamController<Purchase>.broadcast();
  List<Purchase> kept = [];
  bool empty = false;
  final bought = <(Plan, String?)>[];

  @override
  Stream<Purchase> get purchases => _updates.stream;

  @override
  Future<List<Offer>> offers() async => empty
      ? []
      : const [
          (plan: Plan.monthly, price: '₹79.00', amount: 79),
          (plan: Plan.yearly, price: '₹499.00', amount: 499),
          (plan: Plan.lifetime, price: '₹999.00', amount: 999),
        ];

  @override
  Future<List<Purchase>> owned() async => kept;

  @override
  Future<bool> buy(
    Plan plan, {
    required String owner,
    Purchase? replacing,
  }) async {
    bought.add((plan, replacing?.token));
    return true;
  }
}

void main() {
  late _Auth auth;
  late _Shop shop;
  late Map<String, Object?> status;
  late List<String> calls;
  var shops = 0;
  var refuse = 0;

  final later = DateTime(2030, 3, 5).millisecondsSinceEpoch;
  final owner = sha256.convert(utf8.encode('sam')).toString();

  setUp(() {
    auth = _Auth();
    shop = _Shop();
    calls = [];
    shops = 0;
    refuse = 0;
    status = {'plan': 'trial', 'until': later, 'renews': false};
  });

  PlanService service({bool owned = false}) {
    final plans = PlanService(
      auth,
      shop: () {
        shops++;
        return shop;
      },
      client: MockClient((request) async {
        calls.add('${request.method} ${request.body}');
        if (refuse > 0) return http.Response('{}', refuse);
        if (request.method == 'POST') {
          final product = jsonDecode(request.body)['product'] as String;
          status = {
            'plan': product.substring(6),
            'until': product == 'auvia_lifetime' ? null : later,
            'renews': product != 'auvia_lifetime',
          };
        }
        return http.Response(jsonEncode(status), 200);
      }),
    );
    if (!owned) addTearDown(plans.dispose);
    return plans;
  }

  test('leaves Google Play alone while everything is free', () async {
    status = {'plan': 'open'};
    final plans = service();
    await plans.start();
    await plans.loadOffers();
    expect(plans.status!.plan, Plan.open);
    expect(shops, 0);
  });

  test('a purchase counts only once the server confirms it', () async {
    final plans = service();
    await plans.start();
    await plans.loadOffers();
    await plans.buy(Plan.monthly);
    expect(shop.bought, [(Plan.monthly, null)]);
    expect(plans.busy, isTrue);
    expect(plans.status!.plan, Plan.trial);

    refuse = 404;
    shop._updates.add(const Purchase(plan: Plan.monthly, token: 'one'));
    await pumpEventQueue();
    expect((plans.status!.plan, plans.message), (Plan.trial, 'planFailed'));

    refuse = 0;
    shop._updates.add(const Purchase(plan: Plan.monthly, token: 'one'));
    await pumpEventQueue();
    expect((plans.status!.plan, plans.message), (Plan.monthly, null));
    expect(calls.last, 'POST {"product":"auvia_monthly","token":"one"}');
  });

  test('shows waiting, canceled and failed payments', () async {
    final plans = service();
    await plans.start();
    for (final (result, message) in [
      (PurchaseResult.pending, 'planPending'),
      (PurchaseResult.canceled, null),
      (PurchaseResult.failed, 'planFailed'),
    ]) {
      await plans.buy(Plan.yearly);
      shop._updates.add(Purchase(result: result));
      await pumpEventQueue();
      expect((plans.busy, plans.message), (false, message));
    }
    expect(plans.status!.plan, Plan.trial);
  });

  test('switching replaces the running subscription', () async {
    shop.kept = [const Purchase(plan: Plan.monthly, token: 'old', owner: 'x')];
    final plans = service();
    await plans.start();
    await plans.buy(Plan.yearly);
    shop._updates.add(const Purchase(result: PurchaseResult.canceled));
    await pumpEventQueue();
    await plans.buy(Plan.lifetime);
    expect(shop.bought, [(Plan.yearly, 'old'), (Plan.lifetime, null)]);
  });

  test('finishes own purchases, others only when asked', () async {
    shop.kept = [Purchase(plan: Plan.lifetime, token: 'mine', owner: owner)];
    final plans = service();
    await plans.start();
    expect(plans.status!.plan, Plan.lifetime);

    status = {'plan': 'none', 'until': 0, 'renews': false};
    auth.change('kim');
    await pumpEventQueue();
    expect(plans.status!.plan, Plan.none);
    await plans.restore();
    expect(plans.status!.plan, Plan.lifetime);

    shop.kept = [];
    await plans.restore();
    expect(plans.message, 'planNothing');
  });

  test('a slow payment for another plan is finished later', () async {
    status = {'plan': 'monthly', 'until': later, 'renews': true};
    shop.kept = [Purchase(plan: Plan.monthly, token: 'old', owner: owner)];
    final plans = service();
    await plans.start();
    expect(calls, ['GET ']);

    shop.kept.add(Purchase(plan: Plan.lifetime, token: 'new', owner: owner));
    await plans.refresh();
    expect(plans.status!.plan, Plan.lifetime);
    expect(calls.where((call) => call.startsWith('POST')), [
      'POST {"product":"auvia_lifetime","token":"new"}',
    ]);
  });

  test('every language has every text', () {
    for (final MapEntry(key: language, value: texts) in l10n.entries) {
      expect(texts.keys.toSet(), l10n['en']!.keys.toSet(), reason: language);
    }
  });

  group('page', () {
    Future<AppState> start(
      WidgetTester tester, {
      List<String> seen = const [],
    }) async {
      SharedPreferences.setMockInitialValues({
        'alu_migrated_v2': true,
        'alu_notif_asked': true,
        'alu_plans_seen': seen,
      });
      final state = AppState(auth: auth)..plans = service(owned: true);
      await tester.pumpWidget(AppRoot(state: state));
      await tester.pumpAndSettle();
      addTearDown(() => tester.pumpWidget(const SizedBox()));
      return state;
    }

    Future<AppState> open(WidgetTester tester) async {
      final state = await start(tester, seen: ['sam trial', 'sam none']);
      await tester.tap(find.byTooltip('Profile').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Auvia Pro'));
      await tester.pumpAndSettle();
      return state;
    }

    testWidgets('opens by itself once for each new account', (tester) async {
      final state = await start(tester);
      expect(find.text('Continue · ₹499.00'), findsOneWidget);
      final begin = find.text('Start free trial');
      await tester.ensureVisible(begin);
      await tester.pumpAndSettle();
      await tester.tap(begin);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Profile'), findsWidgets);
      expect(find.text('Continue · ₹499.00'), findsNothing);
      await state.plans!.refresh();
      await tester.pumpAndSettle();
      expect(find.text('Continue · ₹499.00'), findsNothing);

      auth.change('kim');
      await tester.pumpAndSettle();
      expect(find.text('Start free trial'), findsOneWidget);
    });

    testWidgets('opens again after logging out and in', (tester) async {
      final state = await start(tester, seen: ['sam trial', 'kim trial']);
      expect(find.text('Start free trial'), findsNothing);
      await state.signOut();
      auth.change('kim');
      await tester.pumpAndSettle();
      expect(find.text('Start free trial'), findsNothing);
      auth.change('sam');
      await tester.pumpAndSettle();
      expect(find.text('Start free trial'), findsOneWidget);
    });

    testWidgets('opens after a failed first connection', (tester) async {
      refuse = 500;
      await start(tester);
      expect(find.text('Start free trial'), findsNothing);
      refuse = 0;
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Start free trial'), findsOneWidget);
    });

    testWidgets('opens again when the trial has ended', (tester) async {
      status = {'plan': 'none', 'until': 0, 'renews': false};
      await start(tester, seen: ['sam trial']);
      expect(find.textContaining('has ended'), findsOneWidget);
      await tester.ensureVisible(find.text('Not now'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Profile'), findsWidgets);
    });

    testWidgets('waits until the login pages are closed', (tester) async {
      status = {'plan': 'open'};
      final state = await start(tester);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(navigator.pushNamed('/confirm-email'));
      await tester.pumpAndSettle();
      status = {'plan': 'trial', 'until': later, 'renews': false};
      await state.plans!.refresh();
      await tester.pumpAndSettle();
      expect(find.text('Start free trial'), findsNothing);
      navigator.popUntil((route) => route.isFirst);
      await tester.pumpAndSettle();
      expect(find.text('Start free trial'), findsOneWidget);
    });

    testWidgets('does not open for free or paid accounts', (tester) async {
      for (final plan in [Plan.open, Plan.monthly, Plan.lifetime]) {
        status = {'plan': plan.name, 'until': later, 'renews': plan.renews};
        await start(tester);
        expect(find.text('Auvia Pro'), findsNothing, reason: plan.name);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('shows coming prices without selling them', (tester) async {
      status = {'plan': 'open'};
      await open(tester);
      for (final price in ['₹79', '₹499', '₹999']) {
        expect(find.text(price), findsOneWidget);
      }
      expect(find.textContaining('Continue'), findsNothing);
    });

    testWidgets('sells the chosen plan at the store price', (tester) async {
      await open(tester);
      expect(find.text('Ends on 5 Mar 2030'), findsOneWidget);
      expect(find.text('−47%'), findsOneWidget);
      final monthly = find.text('₹79.00');
      await tester.ensureVisible(monthly);
      await tester.tap(monthly);
      await tester.pumpAndSettle();
      final buy = find.text('Continue · ₹79.00');
      await tester.ensureVisible(buy);
      await tester.tap(buy);
      await tester.pump();
      expect(shop.bought.single.$1, Plan.monthly);
      shop._updates.add(const Purchase(plan: Plan.monthly, token: 'one'));
      await tester.pumpAndSettle();
      expect(find.text('Renews on 5 Mar 2030'), findsOneWidget);
      expect(find.text('Manage in Google Play'), findsOneWidget);
    });

    testWidgets('explains when the store has no plans', (tester) async {
      shop.empty = true;
      await open(tester);
      expect(find.textContaining('Install Auvia from Google'), findsOneWidget);
    });

    testWidgets('fits a small phone in every language', (tester) async {
      tester.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final state = await open(tester);
      for (final plan in Plan.values) {
        status = {'plan': plan.name, 'until': later, 'renews': plan.renews};
        await state.plans!.loadOffers();
        for (final language in languageNames.keys) {
          await state.setLang(language);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$plan $language');
        }
      }
    });

    testWidgets('offers another try without a connection', (tester) async {
      refuse = 500;
      await open(tester);
      refuse = 0;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Free trial'), findsWidgets);
    });
  });
}
