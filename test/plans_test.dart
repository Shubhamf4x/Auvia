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

  void change(String? id, {bool verified = true}) {
    account = id == null
        ? null
        : Account(id: id, email: '$id@mail.com', verified: verified);
    notifyListeners();
  }

  @override
  Future<String?> idToken({bool fresh = false}) async => account?.id;

  @override
  Future<void> signOut() async => change(null);

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _Shop implements Shop {
  final _updates = StreamController<Purchase>.broadcast();
  List<Purchase> kept = [];
  bool empty = false;
  int freeDays = 7;
  final bought = <(Plan, String?, bool)>[];

  @override
  Stream<Purchase> get purchases => _updates.stream;

  @override
  Future<List<Offer>> offers() async => empty
      ? []
      : [
          for (final (plan, amount) in const [
            (Plan.monthly, 79.0),
            (Plan.yearly, 499.0),
            (Plan.lifetime, 999.0),
          ])
            (
              plan: plan,
              price: '₹${amount.toStringAsFixed(2)}',
              amount: amount,
              freeDays: plan.renews ? freeDays : 0,
            ),
        ];

  @override
  Future<List<Purchase>> owned() async => kept;

  @override
  Future<bool> buy(
    Plan plan, {
    required String owner,
    Purchase? replacing,
    bool chargeNow = false,
  }) async {
    bought.add((plan, replacing?.token, chargeNow));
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
  var refuseClaims = 0;

  final later = DateTime(2030, 3, 5).millisecondsSinceEpoch;
  final owner = sha256.convert(utf8.encode('sam')).toString();

  setUp(() {
    auth = _Auth();
    shop = _Shop();
    calls = [];
    shops = 0;
    refuse = 0;
    refuseClaims = 0;
    status = {'plan': 'none'};
    SharedPreferences.setMockInitialValues({});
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
          if (refuseClaims > 0) return http.Response('{}', refuseClaims);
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
    await plans.load();
    await plans.refresh();
    await plans.loadOffers();
    expect(plans.status!.plan, Plan.open);
    expect(shops, 0);
  });

  test('a purchase counts only once the server confirms it', () async {
    final plans = service();
    await plans.load();
    await plans.refresh();
    await plans.loadOffers();
    await plans.buy(Plan.monthly);
    expect(shop.bought, [(Plan.monthly, null, false)]);
    expect(plans.busy, isTrue);
    expect(plans.status!.plan, Plan.none);

    refuse = 404;
    shop._updates.add(const Purchase(plan: Plan.monthly, token: 'one'));
    await pumpEventQueue();
    expect((plans.status!.plan, plans.message), (Plan.none, 'planFailed'));

    refuse = 0;
    shop._updates.add(const Purchase(plan: Plan.monthly, token: 'one'));
    await pumpEventQueue();
    expect((plans.status!.plan, plans.message), (Plan.monthly, null));
    expect(calls.last, 'POST {"product":"auvia_monthly","token":"one"}');
  });

  test('shows waiting, canceled and failed payments', () async {
    final plans = service();
    await plans.load();
    await plans.refresh();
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
    expect(plans.status!.plan, Plan.none);
  });

  test('switching replaces the running subscription', () async {
    status = {'plan': 'monthly', 'until': later, 'renews': true};
    shop.kept = [Purchase(plan: Plan.monthly, token: 'old', owner: owner)];
    final plans = service();
    await plans.load();
    await plans.refresh();
    Future<void> tryBuying(Plan plan) async {
      await plans.buy(plan);
      shop._updates.add(const Purchase(result: PurchaseResult.canceled));
      await pumpEventQueue();
    }

    await tryBuying(Plan.yearly);
    await tryBuying(Plan.lifetime);
    status['trial'] = true;
    await plans.refresh();
    await tryBuying(Plan.yearly);
    expect(shop.bought, [
      (Plan.yearly, 'old', true),
      (Plan.lifetime, null, false),
      (Plan.yearly, 'old', false),
    ]);
  });

  test('an ended subscription does not block a new one', () async {
    shop.kept = [Purchase(plan: Plan.monthly, token: 'old', owner: owner)];
    refuseClaims = 404;
    final plans = service();
    await plans.load();
    await plans.refresh();
    await plans.buy(Plan.yearly);
    shop._updates.add(const Purchase(result: PurchaseResult.canceled));
    await pumpEventQueue();
    await plans.buy(Plan.monthly);
    expect(shop.bought.map((buy) => (buy.$1, buy.$2)), [
      (Plan.yearly, null),
      (Plan.monthly, null),
    ]);
  });

  test('a known plan works offline until it runs out', () async {
    status = {'plan': 'yearly', 'until': later, 'renews': true};
    final first = service();
    await first.load();
    await first.refresh();
    refuse = 500;
    final second = service();
    await second.load();
    expect((second.status!.plan, second.isAllowed), (Plan.yearly, true));

    auth.change('kim');
    await pumpEventQueue();
    expect(second.isAllowed, isFalse);

    auth.change('sam');
    refuse = 0;
    status = {'plan': 'yearly', 'until': 1000, 'renews': false};
    await second.refresh();
    final third = service();
    await third.load();
    expect(third.status, isNull);
  });

  test('reads the length of a free trial', () {
    expect(['P7D', 'P1W', 'P1M', 'P1Y', ''].map(PlayShop.daysOf), [
      7,
      7,
      30,
      0,
      0,
    ]);
  });

  test('finishes own purchases by itself', () async {
    shop.kept = [Purchase(plan: Plan.lifetime, token: 'mine', owner: owner)];
    final plans = service();
    await plans.load();
    await plans.refresh();
    expect(plans.status!.plan, Plan.lifetime);

    shop.kept = [];
    await plans.restore();
    expect(plans.message, 'planNothing');
  });

  test('a plan bought by another account opens nothing here', () async {
    shop.kept = [Purchase(plan: Plan.monthly, token: 'theirs', owner: owner)];
    refuseClaims = 409;
    auth.account = const Account(id: 'kim', email: 'kim@mail.com');
    final plans = service();
    await plans.load();
    await plans.refresh();
    expect(calls, ['GET ']);

    await plans.restore();
    expect((plans.isAllowed, plans.message), (false, 'planOther'));
    await plans.buy(Plan.monthly);
    expect((plans.busy, plans.message), (false, 'planOther'));
    expect(shop.bought, isEmpty);
    await plans.buy(Plan.yearly);
    expect(shop.bought.single.$2, isNull);
  });

  test('a slow payment for another plan is finished later', () async {
    status = {'plan': 'monthly', 'until': later, 'renews': true};
    shop.kept = [Purchase(plan: Plan.monthly, token: 'old', owner: owner)];
    final plans = service();
    await plans.load();
    await plans.refresh();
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
    final home = find.text('Quick actions');
    final trial = find.text('Start free trial');

    Future<AppState> start(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'alu_migrated_v2': true,
        'alu_notif_asked': true,
      });
      final state = AppState(auth: auth)..plans = service(owned: true);
      await tester.pumpWidget(AppRoot(state: state));
      await tester.pumpAndSettle();
      addTearDown(() => tester.pumpWidget(const SizedBox()));
      return state;
    }

    Future<AppState> open(WidgetTester tester) async {
      final state = await start(tester);
      await tester.tap(find.byTooltip('Profile').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Auvia Pro'));
      await tester.pumpAndSettle();
      return state;
    }

    Future<void> tap(WidgetTester tester, Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pump();
    }

    testWidgets('login leads to the plans and never flashes Home', (
      tester,
    ) async {
      auth.account = null;
      await start(tester);
      auth.change('sam');
      for (var frame = 0; frame < 40; frame++) {
        await tester.pump(const Duration(milliseconds: 25));
        expect(home, findsNothing);
      }
      expect(trial, findsOneWidget);
    });

    testWidgets('there is no way around the plans', (tester) async {
      await start(tester);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      expect(navigator.canPop(), isFalse);
      expect(find.byTooltip('Back'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(home, findsNothing);
      expect(trial, findsOneWidget);
    });

    testWidgets('the free trial starts in Google Play', (tester) async {
      await start(tester);
      expect(find.text('7 days free'), findsNWidgets(2));
      expect(
        find.textContaining('Free for 7 days, then ₹499.00'),
        findsOneWidget,
      );
      await tap(tester, trial);
      expect(shop.bought.single.$1, Plan.yearly);
      expect(home, findsNothing);

      shop._updates.add(const Purchase(result: PurchaseResult.canceled));
      await tester.pumpAndSettle();
      expect(home, findsNothing);

      await tap(tester, trial);
      shop._updates.add(const Purchase(plan: Plan.yearly, token: 'one'));
      await tester.pumpAndSettle();
      expect(home, findsOneWidget);
    });

    testWidgets('a used trial shows the price instead', (tester) async {
      shop.freeDays = 0;
      await start(tester);
      expect(trial, findsNothing);
      expect(find.text('Continue · ₹499.00'), findsOneWidget);
      expect(find.textContaining('days free'), findsNothing);
    });

    testWidgets('the plans return when the plan has ended', (tester) async {
      status = {'plan': 'monthly', 'until': later, 'renews': false};
      final state = await start(tester);
      expect(home, findsOneWidget);
      status = {'plan': 'none'};
      await state.plans!.refresh();
      await tester.pumpAndSettle();
      expect(home, findsNothing);
      expect(trial, findsOneWidget);
    });

    testWidgets('the account can be left from the plans', (tester) async {
      await start(tester);
      await tester.scrollUntilVisible(find.text('Delete account'), 300);
      expect(find.text('sam@mail.com'), findsOneWidget);
      expect(find.text('Delete account'), findsOneWidget);
      await tap(tester, find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(trial, findsNothing);
      expect(find.text('Sign in'), findsOneWidget);
    });

    testWidgets('an email is confirmed before the plans', (tester) async {
      auth.change('sam', verified: false);
      await start(tester);
      expect(find.text('Check your inbox'), findsOneWidget);
      expect(calls, isEmpty);
      auth.change('sam');
      await tester.pumpAndSettle();
      expect(trial, findsOneWidget);
    });

    testWidgets('free and paid accounts go straight in', (tester) async {
      for (final plan in [Plan.open, ...Plan.forSale]) {
        status = {'plan': plan.name, 'until': later, 'renews': plan.renews};
        await start(tester);
        expect(home, findsOneWidget, reason: plan.name);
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

    testWidgets('switches plans at the store price', (tester) async {
      status = {'plan': 'monthly', 'until': later, 'renews': true};
      shop
        ..freeDays = 0
        ..kept = [Purchase(plan: Plan.monthly, token: 'old', owner: owner)];
      await open(tester);
      expect(find.text('Renews on 5 Mar 2030'), findsOneWidget);
      expect(find.text('Manage in Google Play'), findsOneWidget);
      expect(find.text('Save 47%'), findsOneWidget);
      await tap(tester, find.text('Continue · ₹499.00'));
      expect(shop.bought, [(Plan.yearly, 'old', true)]);
      shop._updates.add(
        const Purchase(result: PurchaseResult.failed, problem: 'itemNotOwned'),
      );
      await tester.pumpAndSettle();
      expect(find.text('itemNotOwned'), findsOneWidget);
      shop._updates.add(const Purchase(plan: Plan.yearly, token: 'new'));
      await tester.pumpAndSettle();
      expect(find.text('itemNotOwned'), findsNothing);
      expect(find.text('Yearly'), findsOneWidget);
    });

    testWidgets('explains when the store has no plans', (tester) async {
      shop.empty = true;
      await start(tester);
      expect(find.textContaining('Install Auvia from Google'), findsOneWidget);
      shop.empty = false;
      await tap(tester, find.text('Try again'));
      await tester.pumpAndSettle();
      expect(trial, findsOneWidget);
    });

    testWidgets('fits a small phone in every language', (tester) async {
      tester.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final state = await start(tester);
      Future<void> check(Plan plan) async {
        status = {
          'plan': plan.name,
          'until': later,
          'renews': plan.renews,
          'trial': plan == Plan.yearly,
        };
        await state.plans!.loadOffers();
        for (final language in languageNames.keys) {
          await state.setLang(language);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$plan $language');
        }
      }

      await check(Plan.none);
      status = {'plan': 'open'};
      await state.plans!.refresh();
      await tester.pumpAndSettle();
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(navigator.pushNamed('/plans'));
      await tester.pumpAndSettle();
      for (final plan in [Plan.open, ...Plan.forSale]) {
        await check(plan);
      }
    });

    testWidgets('keeps trying without a connection', (tester) async {
      refuse = 500;
      await start(tester);
      expect(home, findsNothing);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      refuse = 0;
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(trial, findsOneWidget);
    });
  });
}
