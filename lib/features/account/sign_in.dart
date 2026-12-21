import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/scope.dart';
import '../../services/auth_service.dart';
import '../../widgets/common.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static const _minPassword = 8;

  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _creating = false;
  bool _hidden = true;
  bool _busy = false;
  AuthFailure? _failure;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<bool> Function(AuthService auth) action) async {
    if (_busy) return;
    final auth = AppScope.of(context).auth!;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _failure = null;
    });
    AuthFailure? failure;
    var signedIn = false;
    try {
      signedIn = await action(auth);
    } on AuthException catch (error) {
      failure = error.failure;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failure = failure;
    });
    if (signedIn) Navigator.maybePop(context);
  }

  String _validEmail() {
    final email = _email.text.trim();
    if (_emailPattern.hasMatch(email)) return email;
    throw const AuthException(AuthFailure.email);
  }

  void _submit() => _run((auth) async {
    final email = _validEmail();
    final password = _password.text;
    if (_creating) {
      if (password.length < _minPassword) {
        throw const AuthException(AuthFailure.password);
      }
      await auth.signUp(_name.text.trim(), email, password);
    } else {
      if (password.isEmpty) {
        throw const AuthException(AuthFailure.credentials);
      }
      await auth.signIn(email, password);
    }
    TextInput.finishAutofillContext();
    return true;
  });

  void _reset() => _run((auth) async {
    await auth.resetPassword(_validEmail());
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t(context, 'linkSent'))));
    }
    return false;
  });

  void _switchMode() => setState(() {
    _creating = !_creating;
    _failure = null;
  });

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.canPop(context);
    const gap = SizedBox(height: 12);

    return GlowScaffold(
      placement: GlowPlacement.top,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AutofillGroup(
                child: Column(
                  children: [
                    if (canPop) const TopBar(),
                    const HeroOrb(icon: Symbols.auto_awesome_rounded, size: 92),
                    const SizedBox(height: 20),
                    Text('Auvia', style: AppText.display),
                    const SizedBox(height: 6),
                    Text(
                      t(context, 'signInMsg'),
                      style: AppText.body,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 26),
                    PrimaryButton(
                      label: t(context, 'googleSignIn'),
                      leading: const SizedBox.square(
                        dimension: 20,
                        child: CustomPaint(painter: _GoogleMark()),
                      ),
                      solid: false,
                      onTap: _busy
                          ? null
                          : () => _run((auth) => auth.signInWithGoogle()),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Row(
                        children: [
                          const Expanded(child: Divider()),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              t(context, 'orL'),
                              style: AppText.caption,
                            ),
                          ),
                          const Expanded(child: Divider()),
                        ],
                      ),
                    ),
                    if (_creating) ...[
                      TextField(
                        controller: _name,
                        style: AppText.bodyStrong,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.name],
                        decoration: InputDecoration(
                          hintText: t(context, 'nameL'),
                        ),
                      ),
                      gap,
                    ],
                    TextField(
                      controller: _email,
                      style: AppText.bodyStrong,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.email],
                      decoration: InputDecoration(
                        hintText: t(context, 'emailL'),
                      ),
                    ),
                    gap,
                    TextField(
                      controller: _password,
                      style: AppText.bodyStrong,
                      obscureText: _hidden,
                      textInputAction: TextInputAction.done,
                      autofillHints: [
                        _creating
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        hintText: t(context, 'passwordL'),
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _hidden = !_hidden),
                          icon: Icon(
                            _hidden
                                ? Symbols.visibility_rounded
                                : Symbols.visibility_off_rounded,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                    if (_failure != null) ...[
                      gap,
                      Text(
                        t(context, _failure!.messageKey),
                        style: AppText.label.copyWith(color: AppColors.danger),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (_busy)
                      const SizedBox(
                        height: 56,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else
                      PrimaryButton(
                        label: t(
                          context,
                          _creating ? 'createAccount' : 'signIn',
                        ),
                        onTap: _submit,
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      children: [
                        TextButton(
                          onPressed: _busy ? null : _switchMode,
                          child: Text(
                            t(context, _creating ? 'signIn' : 'createAccount'),
                          ),
                        ),
                        if (!_creating)
                          TextButton(
                            onPressed: _busy ? null : _reset,
                            child: Text(t(context, 'forgotPassword')),
                          ),
                      ],
                    ),
                    if (!canPop)
                      TextButton(
                        onPressed: _busy
                            ? null
                            : AppScope.of(context).skipSignIn,
                        child: Text(
                          t(context, 'skipSignIn'),
                          style: AppText.label,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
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
