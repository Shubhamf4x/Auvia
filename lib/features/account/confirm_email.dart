import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/scope.dart';
import '../../services/auth_service.dart';
import '../../widgets/common.dart';
import 'auth_frame.dart';

class ConfirmEmailScreen extends StatefulWidget {
  const ConfirmEmailScreen({super.key});

  @override
  State<ConfirmEmailScreen> createState() => _ConfirmEmailScreenState();
}

class _ConfirmEmailScreenState extends State<ConfirmEmailScreen>
    with AuthActions {
  void _say(String key) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t(context, key))));

  Future<void> _check() async {
    await attempt((auth) async {
      await auth.refresh();
      return true;
    });
    if (!mounted || failure != null) return;
    final account = AppScope.of(context).account;
    if (!(account?.verified ?? true)) _say('notConfirmed');
  }

  Future<bool> _signOut(AuthService auth) async {
    await auth.signOut();
    return true;
  }

  Future<void> _sendAgain() async {
    final sent = await attempt((auth) async {
      await auth.sendVerification();
      return true;
    });
    if (sent && mounted) _say('linkSent');
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: t(context, 'signUpT'),
      heading: t(context, 'checkInbox'),
      children: [
        Text(t(context, 'openLink'), style: AppText.body),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(AppRadius.field),
          ),
          child: Row(
            children: [
              Icon(
                Symbols.mark_email_unread_rounded,
                color: AppColors.accentSoft,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  AppScope.of(context).account?.email ?? '',
                  style: AppText.bodyStrong,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        errorText(),
        submitButton(t(context, 'iConfirmed'), _check),
        const SizedBox(height: 10),
        PrimaryButton(
          label: t(context, 'sendAgain'),
          solid: false,
          onTap: busy ? null : _sendAgain,
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: busy ? null : () => attempt(_signOut),
            child: Text(t(context, 'signOut')),
          ),
        ),
      ],
    );
  }
}
