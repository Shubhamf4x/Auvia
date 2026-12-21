import 'package:ai_life_utility/app.dart';
import 'package:ai_life_utility/data/app_state.dart';
import 'package:ai_life_utility/services/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuth extends AuthService {
  @override
  Account? account;
  AuthFailure? failure;
  bool cancelGoogle = false;
  final calls = <String>[];

  _FakeAuth([this.account]);

  Future<void> _do(String call, [Account? next]) async {
    calls.add(call);
    if (failure != null) throw AuthException(failure!);
    account = next;
    notifyListeners();
  }

  @override
  Future<bool> signInWithGoogle() async {
    if (cancelGoogle) return false;
    await _do('google', const Account(email: 'g@mail.com', name: 'Gita'));
    return true;
  }

  @override
  Future<void> signIn(String email, String password) =>
      _do('in $email $password', Account(email: email));

  @override
  Future<void> signUp(String name, String email, String password) => _do(
    'up $name $email $password',
    Account(email: email, name: name, verified: false),
  );

  @override
  Future<void> resetPassword(String email) => _do('reset $email', account);

  @override
  Future<void> sendVerification() => _do('verify', account);

  @override
  Future<void> refresh() async => calls.add('refresh');

  @override
  Future<void> signOut() => _do('out');

  @override
  Future<void> deleteAccount() => _do('delete');
}

void main() {
  Future<AppState> start(
    WidgetTester tester,
    AuthService? auth, {
    Map<String, Object> saved = const {},
    Size size = const Size(360, 720),
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({
      'alu_migrated_v2': true,
      'alu_notif_asked': true,
      ...saved,
    });
    final state = AppState(auth: auth);
    await tester.pumpWidget(AppRoot(state: state));
    await tester.pumpAndSettle();
    return state;
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final target = find.text(text).last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> enter(WidgetTester tester, String hint, String text) =>
      tester.enterText(find.widgetWithText(TextField, hint), text);

  Future<void> openProfile(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Profile').last);
    await tester.pumpAndSettle();
  }

  final google = find.text('Continue with Google');
  final home = find.text('Quick Actions');

  testWidgets('Google sign-in opens Home and fills in the name', (
    tester,
  ) async {
    final auth = _FakeAuth()..cancelGoogle = true;
    final state = await start(tester, auth);
    expect(home, findsNothing);
    await tester.tap(google);
    await tester.pumpAndSettle();
    expect(google, findsOneWidget);

    auth.cancelGoogle = false;
    await tester.tap(google);
    await tester.pumpAndSettle();
    expect(home, findsOneWidget);
    expect(state.userName, 'Gita');
  });

  testWidgets('a name chosen before is kept', (tester) async {
    final state = await start(tester, _FakeAuth(), saved: {'alu_name': 'Sam'});
    await tester.tap(google);
    await tester.pumpAndSettle();
    expect(state.userName, 'Sam');
  });

  testWidgets('email sign-in checks the address and reports errors', (
    tester,
  ) async {
    final auth = _FakeAuth()..failure = AuthFailure.credentials;
    await start(tester, auth);
    await enter(tester, 'Email', 'sam@');
    await enter(tester, 'Password', 'secret');
    await tap(tester, 'Sign in');
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(auth.calls, isEmpty);

    await enter(tester, 'Email', ' sam@mail.com ');
    await tap(tester, 'Sign in');
    expect(find.text('Wrong email or password.'), findsOneWidget);

    auth.failure = null;
    await tap(tester, 'Sign in');
    expect(auth.calls.last, 'in sam@mail.com secret');
    expect(home, findsOneWidget);
  });

  testWidgets('creating an account needs 8 characters', (tester) async {
    final auth = _FakeAuth();
    await start(tester, auth);
    await tap(tester, 'Create account');
    await enter(tester, 'Name', 'Sam');
    await enter(tester, 'Email', 'sam@mail.com');
    await enter(tester, 'Password', '1234567');
    await tap(tester, 'Create account');
    expect(find.text('Use at least 8 characters.'), findsOneWidget);

    await enter(tester, 'Password', '12345678');
    await tap(tester, 'Create account');
    expect(auth.calls, ['up Sam sam@mail.com 12345678']);
    await openProfile(tester);
    await tap(tester, 'Confirm your email');
    expect(auth.calls.last, 'verify');
    expect(find.text('Check your inbox for a link.'), findsOneWidget);
  });

  testWidgets('a forgotten password sends a link', (tester) async {
    final auth = _FakeAuth();
    await start(tester, auth);
    await enter(tester, 'Email', 'sam@mail.com');
    await tap(tester, 'Forgot password?');
    expect(auth.calls, ['reset sam@mail.com']);
    expect(find.text('Check your inbox for a link.'), findsOneWidget);
    expect(google, findsOneWidget);
  });

  testWidgets('skipping is remembered and Profile can sign in later', (
    tester,
  ) async {
    await start(tester, _FakeAuth());
    await tap(tester, 'Continue without an account');
    expect(home, findsOneWidget);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool('alu_sign_in_skipped'), isTrue);

    await openProfile(tester);
    await tap(tester, 'Sign in');
    expect(find.text('Continue without an account'), findsNothing);
    await tester.tap(google);
    await tester.pumpAndSettle();
    expect(google, findsNothing);
    expect(find.text('g@mail.com'), findsOneWidget);
  });

  testWidgets('sign-out returns to the sign-in screen', (tester) async {
    final auth = _FakeAuth(const Account(email: 'sam@mail.com'));
    await start(tester, auth, saved: {'alu_sign_in_skipped': true});
    await openProfile(tester);
    await tap(tester, 'Sign out');
    expect(auth.calls, ['out']);
    expect(google, findsOneWidget);
  });

  testWidgets('deleting asks first and explains a refusal', (tester) async {
    final auth = _FakeAuth(const Account(email: 'sam@mail.com'))
      ..failure = AuthFailure.recentLogin;
    await start(tester, auth);
    await openProfile(tester);
    await tap(tester, 'Delete account');
    await tap(tester, 'Cancel');
    expect(auth.calls, isEmpty);

    await tap(tester, 'Delete account');
    await tap(tester, 'Delete account');
    expect(
      find.text('For your safety, sign out and in again first.'),
      findsOneWidget,
    );
    expect(google, findsNothing);

    auth.failure = null;
    await tap(tester, 'Delete account');
    await tap(tester, 'Delete account');
    expect(auth.account, isNull);
    expect(google, findsOneWidget);
  });

  testWidgets('no lock is left, even when it was on before', (tester) async {
    await start(
      tester,
      null,
      saved: {'alu_app_lock': true, 'alu_biometrics': true},
    );
    expect(home, findsOneWidget);
    await openProfile(tester);
    expect(find.text('App Lock'), findsNothing);
    expect(find.text('Account'), findsNothing);
  });

  testWidgets('the sign-in screen fits a small phone', (tester) async {
    for (final lang in ['en', 'de', 'ar', 'ta']) {
      await start(
        tester,
        _FakeAuth(),
        saved: {'alu_lang': lang},
        size: const Size(320, 568),
        textScale: 1.4,
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('service errors become clear messages', () {
    expect(AuthFailure.fromCode('invalid-credential'), AuthFailure.credentials);
    expect(AuthFailure.fromCode('email-already-in-use'), AuthFailure.emailUsed);
    expect(AuthFailure.fromCode('network-request-failed'), AuthFailure.network);
    expect(AuthFailure.fromCode('something-new'), AuthFailure.other);
  });
}
