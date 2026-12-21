import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/app_state.dart';
import '../../data/scope.dart';
import '../../widgets/common.dart';
import 'auth_frame.dart';

class ConfirmEmailScreen extends StatefulWidget {
  const ConfirmEmailScreen({super.key});

  @override
  State<ConfirmEmailScreen> createState() => _ConfirmEmailScreenState();
}

class _ConfirmEmailScreenState extends State<ConfirmEmailScreen>
    with AuthActions {
  AppState? _state;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppScope.of(context);
    if (state == _state) return;
    _state?.removeListener(_leaveWhenConfirmed);
    _state = state..addListener(_leaveWhenConfirmed);
  }

  @override
  void dispose() {
    _state?.removeListener(_leaveWhenConfirmed);
    super.dispose();
  }

  void _leaveWhenConfirmed() {
    if (mounted && (_state!.account?.verified ?? false)) leave();
  }

  void _say(String key) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t(context, key))));

  Future<void> _check() async {
    await attempt((auth) async {
      await auth.refresh();
      return true;
    });
    if (mounted && !(_state!.account?.verified ?? false)) _say('notConfirmed');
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
                  _state?.account?.email ?? '',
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
            onPressed: busy ? null : leave,
            child: Text(t(context, 'doLater')),
          ),
        ),
      ],
    );
  }
}
