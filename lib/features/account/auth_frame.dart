import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/scope.dart';
import '../../services/auth_service.dart';
import '../../widgets/brand_star.dart';
import '../../widgets/common.dart';
import '../../widgets/orb.dart';

class Wordmark extends StatelessWidget {
  final double size;
  const Wordmark({super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BrandStar(size: size),
        SizedBox(width: size * 0.35),
        Text('Auvia', style: AppText.pageTitle.copyWith(fontSize: size)),
      ],
    );
  }
}

class AuthPage extends StatelessWidget {
  final String title;
  final String heading;
  final List<Widget> children;

  const AuthPage({
    super.key,
    required this.title,
    required this.heading,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return GlowScaffold(
      placement: GlowPlacement.top,
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, 8, 20, bottomInset(context)),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (Navigator.canPop(context)) TopBar(title: title),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOut,
                      child: typing
                          ? const SizedBox(height: 14)
                          : const Padding(
                              padding: EdgeInsets.only(top: 22, bottom: 14),
                              child: Center(
                                child: Orb(size: 96, grounded: true),
                              ),
                            ),
                    ),
                    Text(
                      heading,
                      style: AppText.pageTitle,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 22),
                    ...children,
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

class AuthField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? helper;
  final TextInputType? keyboardType;
  final TextCapitalization capitalization;
  final Iterable<String> autofillHints;
  final bool obscure;
  final Widget? suffix;
  final VoidCallback? onDone;

  const AuthField({
    super.key,
    required this.label,
    required this.controller,
    required this.autofillHints,
    this.hint,
    this.helper,
    this.keyboardType,
    this.capitalization = TextCapitalization.none,
    this.obscure = false,
    this.suffix,
    this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppText.label.copyWith(color: AppColors.textPrimary),
          ),
          const SizedBox(height: 8),
          Semantics(
            label: label,
            child: TextField(
              controller: controller,
              style: AppText.bodyStrong,
              keyboardType: keyboardType,
              textCapitalization: capitalization,
              autocorrect: false,
              obscureText: obscure,
              autofillHints: autofillHints,
              textInputAction: onDone == null
                  ? TextInputAction.next
                  : TextInputAction.done,
              onSubmitted: onDone == null ? null : (_) => onDone!(),
              decoration: InputDecoration(
                hintText: hint,
                helperText: helper,
                helperStyle: AppText.caption,
                suffixIcon: suffix,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

mixin AuthActions<T extends StatefulWidget> on State<T> {
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  bool busy = false;
  AuthFailure? failure;

  Future<bool> attempt(Future<bool> Function(AuthService auth) action) async {
    if (busy) return false;
    final auth = AppScope.of(context).auth!;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      failure = null;
    });
    AuthFailure? problem;
    var succeeded = false;
    try {
      succeeded = await action(auth);
    } on AuthException catch (error) {
      problem = error.failure;
    }
    if (mounted) {
      setState(() {
        busy = false;
        failure = problem;
      });
    }
    return succeeded;
  }

  String validEmail(TextEditingController controller) {
    final email = controller.text.trim();
    if (_emailPattern.hasMatch(email)) return email;
    throw const AuthException(AuthFailure.email);
  }

  void leave() => Navigator.of(context).popUntil((route) => route.isFirst);

  Widget errorText() => failure == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(
            t(context, failure!.messageKey),
            style: AppText.label.copyWith(color: AppColors.danger),
          ),
        );

  Widget submitButton(String label, VoidCallback onTap) => busy
      ? const SizedBox(
          height: 56,
          child: Center(child: CircularProgressIndicator()),
        )
      : PrimaryButton(label: label, onTap: onTap);
}
