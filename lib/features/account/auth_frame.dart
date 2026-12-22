import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/scope.dart';
import '../../services/auth_service.dart';
import '../../widgets/common.dart';
import 'night_sky.dart';

const _sheetShape = BorderRadius.vertical(top: Radius.circular(32));

class AuthSheet extends StatelessWidget {
  final Widget child;
  const AuthSheet({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: _sheetShape,
      ),
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: child,
        ),
      ),
    );
  }
}

class AuthBackdrop extends StatelessWidget {
  final Widget child;
  const AuthBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: AppColors.surface,
        systemNavigationBarIconBrightness: AppColors.isLight
            ? Brightness.dark
            : Brightness.light,
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: NightSky()),
          Scaffold(backgroundColor: Colors.transparent, body: child),
        ],
      ),
    );
  }
}

class Wordmark extends StatelessWidget {
  final double size;
  const Wordmark({super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Symbols.auto_awesome_rounded,
          fill: 1,
          color: Colors.white,
          size: size,
        ),
        SizedBox(width: size * 0.35),
        Text(
          'Auvia',
          style: AppText.pageTitle.copyWith(
            color: Colors.white,
            fontSize: size,
            fontWeight: FontWeight.w600,
          ),
        ),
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
    final height = MediaQuery.sizeOf(context).height;

    return AuthBackdrop(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              height: typing ? 56 : (height * 0.16).clamp(72.0, 150.0),
              padding: const EdgeInsets.symmetric(horizontal: 24),
              alignment: AlignmentDirectional.centerStart,
              child: const Wordmark(),
            ),
            Expanded(
              child: AuthSheet(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    14,
                    20,
                    bottomInset(context),
                  ),
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (Navigator.canPop(context)) TopBar(title: title),
                        const SizedBox(height: 18),
                        Text(
                          heading,
                          style: AppText.pageTitle.copyWith(
                            fontSize: 26,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 18),
                        ...children,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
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
                fillColor: AppColors.surfaceAlt,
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
