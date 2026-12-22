import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/app_state.dart';
import '../../data/scope.dart';
import '../../services/auth_service.dart';
import '../../widgets/common.dart';

class AccountSection extends StatelessWidget {
  const AccountSection({super.key});

  @override
  Widget build(BuildContext context) => StateRefresher(builder: _content);

  Widget _content(BuildContext context, AppState state) {
    final account = state.account;

    Widget row(IconData icon, String key, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassRow(
        disc: true,
        icon: icon,
        label: t(context, key),
        onTap: onTap,
        trailing: Icon(
          Symbols.chevron_right_rounded,
          color: AppColors.textFaint,
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 26, 4, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t(context, 'accountL'), style: AppText.sectionHeading),
              if (account != null) ...[
                const SizedBox(height: 4),
                Text(account.email, style: AppText.caption),
              ],
            ],
          ),
        ),
        if (account == null)
          row(
            Symbols.login_rounded,
            'signIn',
            () => Navigator.pushNamed(context, '/sign-in'),
          )
        else ...[
          if (!account.verified)
            row(
              Symbols.mark_email_unread_rounded,
              'verifyEmail',
              () =>
                  _run(context, state.auth!.sendVerification, done: 'linkSent'),
            ),
          row(
            Symbols.logout_rounded,
            'signOut',
            () => _run(context, state.signOut),
          ),
          row(
            Symbols.person_remove_rounded,
            'deleteAccount',
            () => _confirmDelete(context),
          ),
        ],
      ],
    );
  }

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action, {
    String? done,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final messages = {
      for (final failure in AuthFailure.values)
        failure: t(context, failure.messageKey),
    };
    var message = done == null ? null : t(context, done);
    try {
      await action();
    } on AuthException catch (error) {
      message = messages[error.failure];
    }
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final subscribed =
        AppScope.of(context).plans?.status?.plan.renews ?? false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(t(dialog, 'deleteAccount'), style: AppText.sectionHeading),
        content: Text(
          [
            t(dialog, 'deleteAccountMsg'),
            if (subscribed) t(dialog, 'planKeep'),
          ].join('\n\n'),
          style: AppText.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(t(dialog, 'cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(
              t(dialog, 'deleteAccount'),
              style: AppText.bodyStrong.copyWith(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await _run(context, AppScope.of(context).deleteAccount);
  }
}
