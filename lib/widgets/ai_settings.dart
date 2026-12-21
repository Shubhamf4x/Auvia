import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../data/scope.dart';
import '../services/ai/ai_engine.dart';
import '../services/ai/phone_ai.dart';
import 'common.dart';

String aiErrorText(BuildContext context, AiFailure reason) =>
    t(context, switch (reason) {
      AiFailure.notReady => 'aiSetupMsg',
      AiFailure.failed => 'aiFailed',
    });

Future<void> showAiSettingsSheet(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => const _AiSettings(),
);

class _AiSettings extends StatelessWidget {
  const _AiSettings();

  @override
  Widget build(BuildContext context) => StateRefresher(
    builder: (context, state) {
      final phone = state.phoneAi;
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          24,
          20,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(t(context, 'aiAssistant'), style: AppText.pageTitle),
            const SizedBox(height: 6),
            Text(t(context, 'aiSetupMsg'), style: AppText.body),
            const SizedBox(height: 18),
            if (phone != null) _PhoneOption(phone: phone),
          ],
        ),
      );
    },
  );
}

class _PhoneOption extends StatelessWidget {
  final PhoneAi phone;
  const _PhoneOption({required this.phone});

  @override
  Widget build(BuildContext context) {
    final status = phone.status;
    final size = '${(phone.downloadBytes / 1e6).round()} MB';
    final message = switch (status) {
      PhoneAiStatus.unsupported => t(context, 'aiUnsupported'),
      PhoneAiStatus.crashed => t(context, 'aiCrashed'),
      _ when phone.downloadFailed => t(context, 'updateNoNetwork'),
      _ => t(context, 'aiPhoneMsg').replaceFirst('{size}', size),
    };
    return _Option(
      icon: Symbols.smartphone_rounded,
      title: t(context, 'aiPhone'),
      message: message,
      active: status == PhoneAiStatus.ready,
      action: switch (status) {
        PhoneAiStatus.checking || PhoneAiStatus.unsupported => null,
        PhoneAiStatus.missing => PrimaryButton(
          label: '${t(context, 'downloadUpdate')} · $size',
          icon: Symbols.download_rounded,
          onTap: phone.download,
        ),
        PhoneAiStatus.downloading => Column(
          children: [
            LinearProgressIndicator(
              value: phone.progress / 100,
              color: AppColors.accent,
              backgroundColor: AppColors.surfaceAlt,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
            ),
            const SizedBox(height: 10),
            PrimaryButton(
              label: '${t(context, 'cancel')} · ${phone.progress}%',
              solid: false,
              onTap: phone.cancelDownload,
            ),
          ],
        ),
        PhoneAiStatus.ready || PhoneAiStatus.crashed => PrimaryButton(
          label: t(context, 'aiRemove'),
          solid: false,
          onTap: phone.remove,
        ),
      },
    );
  }
}

class _Option extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final bool active;
  final Widget? action;

  const _Option({
    required this.icon,
    required this.title,
    required this.message,
    required this.active,
    required this.action,
  });

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 22, color: AppColors.accentSoft),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: AppText.cardTitle)),
            if (active)
              Text(
                t(context, 'aiReady'),
                style: AppText.label.copyWith(color: AppColors.success),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(message, style: AppText.body),
        if (action != null) ...[const SizedBox(height: 14), action!],
      ],
    ),
  );
}
