import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../services/auth_service.dart';
import '../../widgets/common.dart';
import 'auth_frame.dart';

class LogInScreen extends StatefulWidget {
  const LogInScreen({super.key});

  @override
  State<LogInScreen> createState() => _LogInScreenState();
}

class _LogInScreenState extends State<LogInScreen> with AuthActions {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final signedIn = await attempt((auth) async {
      final email = validEmail(_email);
      if (_password.text.isEmpty) {
        throw const AuthException(AuthFailure.credentials);
      }
      await auth.signIn(email, _password.text);
      TextInput.finishAutofillContext();
      return true;
    });
    if (signedIn && mounted) leave();
  }

  Future<void> _reset() async {
    final sent = await attempt((auth) async {
      await auth.resetPassword(validEmail(_email));
      return true;
    });
    if (!sent || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t(context, 'linkSent'))));
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: t(context, 'signIn'),
      heading: t(context, 'welcomeBack'),
      children: [
        _EmailField(_email),
        _PasswordField(
          controller: _password,
          hint: AutofillHints.password,
          onDone: _submit,
        ),
        errorText(),
        submitButton(t(context, 'signIn'), _submit),
        const SizedBox(height: 6),
        Center(
          child: TextButton(
            onPressed: busy ? null : _reset,
            child: Text(t(context, 'forgotPassword')),
          ),
        ),
        const _Or(),
        _googleButton(this),
        _SwitchLink(label: 'createAccount', route: busy ? null : '/sign-up'),
      ],
    );
  }
}

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> with AuthActions {
  static const _minPassword = 8;

  final _email = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  bool _emailDone = false;

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  void _continue() => setState(() {
    try {
      validEmail(_email);
      failure = null;
      _emailDone = true;
    } on AuthException catch (error) {
      failure = error.failure;
    }
  });

  void _editEmail() => setState(() {
    failure = null;
    _emailDone = false;
  });

  Future<void> _submit() async {
    final navigator = Navigator.of(context);
    final created = await attempt((auth) async {
      if (_password.text.length < _minPassword) {
        throw const AuthException(AuthFailure.password);
      }
      await auth.signUp(_name.text.trim(), validEmail(_email), _password.text);
      TextInput.finishAutofillContext();
      return true;
    });
    if (created && mounted) navigator.pushReplacementNamed('/confirm-email');
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_emailDone && !busy,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !busy) _editEmail();
      },
      child: _emailDone ? _details() : _start(),
    );
  }

  Widget _start() => AuthPage(
    key: const ValueKey('email'),
    title: t(context, 'signUpT'),
    heading: t(context, 'createAccount'),
    children: [
      _EmailField(_email, onDone: _continue),
      errorText(),
      submitButton(t(context, 'continueL'), _continue),
      const _Or(),
      _googleButton(this),
      _SwitchLink(label: 'signIn', route: busy ? null : '/log-in'),
    ],
  );

  Widget _details() => AuthPage(
    key: const ValueKey('details'),
    title: t(context, 'signUpT'),
    heading: t(context, 'choosePassword'),
    children: [
      Text(_email.text.trim(), style: AppText.body),
      const SizedBox(height: 18),
      AuthField(
        label: t(context, 'nameL'),
        controller: _name,
        autofillHints: const [AutofillHints.name],
        capitalization: TextCapitalization.words,
      ),
      _PasswordField(
        controller: _password,
        hint: AutofillHints.newPassword,
        helper: failure == AuthFailure.password
            ? null
            : t(context, 'errPassword'),
        onDone: _submit,
      ),
      errorText(),
      submitButton(t(context, 'createAccount'), _submit),
    ],
  );
}

Widget _googleButton(AuthActions actions) => PrimaryButton(
  label: t(actions.context, 'googleSignIn'),
  leading: const SizedBox.square(
    dimension: 20,
    child: CustomPaint(painter: _GoogleMark()),
  ),
  solid: false,
  onTap: actions.busy
      ? null
      : () async {
          final signedIn = await actions.attempt(
            (auth) => auth.signInWithGoogle(),
          );
          if (signedIn && actions.mounted) actions.leave();
        },
);

class _EmailField extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback? onDone;
  const _EmailField(this.controller, {this.onDone});

  @override
  Widget build(BuildContext context) => AuthField(
    label: t(context, 'emailL'),
    controller: controller,
    hint: 'name@example.com',
    keyboardType: TextInputType.emailAddress,
    autofillHints: const [AutofillHints.email],
    onDone: onDone,
  );
}

class _PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final String? helper;
  final VoidCallback onDone;

  const _PasswordField({
    required this.controller,
    required this.hint,
    required this.onDone,
    this.helper,
  });

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => AuthField(
    label: t(context, 'passwordL'),
    controller: widget.controller,
    helper: widget.helper,
    autofillHints: [widget.hint],
    obscure: _hidden,
    onDone: widget.onDone,
    suffix: IconButton(
      onPressed: () => setState(() => _hidden = !_hidden),
      icon: Icon(
        _hidden ? Symbols.visibility_rounded : Symbols.visibility_off_rounded,
        color: AppColors.textSecondary,
      ),
    ),
  );
}

class _SwitchLink extends StatelessWidget {
  final String label;
  final String? route;
  const _SwitchLink({required this.label, required this.route});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Center(
      child: TextButton(
        onPressed: route == null
            ? null
            : () => Navigator.pushReplacementNamed(context, route!),
        child: Text(t(context, label)),
      ),
    ),
  );
}

class _Or extends StatelessWidget {
  const _Or();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(t(context, 'orL'), style: AppText.caption),
        ),
        const Expanded(child: Divider()),
      ],
    ),
  );
}

class _GoogleMark extends CustomPainter {
  const _GoogleMark();

  static const _blue = Color(0xFF4285F4);

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.21;
    final ring = (Offset.zero & size).deflate(stroke / 2);
    void arc(double from, double to, Color color) => canvas.drawArc(
      ring,
      from * math.pi / 180,
      (to - from) * math.pi / 180,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = color,
    );
    arc(210, 318, const Color(0xFFEA4335));
    arc(150, 210, const Color(0xFFFBBC05));
    arc(45, 150, const Color(0xFF34A853));
    arc(0, 45, _blue);
    canvas.drawRect(
      Rect.fromLTRB(
        size.width / 2,
        (size.height - stroke) / 2,
        size.width,
        (size.height + stroke) / 2,
      ),
      Paint()..color = _blue,
    );
  }

  @override
  bool shouldRepaint(_GoogleMark old) => false;
}
