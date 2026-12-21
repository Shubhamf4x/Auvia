import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../data/scope.dart';
import '../services/ai/ai_engine.dart';
import 'common.dart';

String aiErrorText(BuildContext context, AiFailure reason) =>
    t(context, switch (reason) {
      AiFailure.notReady => 'aiSetupMsg',
      AiFailure.noInternet => 'errNetwork',
      AiFailure.unconfirmed => 'openLink',
      AiFailure.busy => 'aiBusy',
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
    builder: (context, state) => SingleChildScrollView(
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
          Row(
            children: [
              Expanded(
                child: Text(
                  t(context, 'aiAssistant'),
                  style: AppText.pageTitle,
                ),
              ),
              if (state.aiAllowed)
                Text(
                  t(context, 'aiReady'),
                  style: AppText.label.copyWith(color: AppColors.success),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(t(context, 'aiConsent'), style: AppText.body),
          const SizedBox(height: 18),
          PrimaryButton(
            label: t(context, state.aiAllowed ? 'aiTurnOff' : 'aiTurnOn'),
            solid: !state.aiAllowed,
            onTap: () {
              state.setAiAllowed(!state.aiAllowed);
              Navigator.pop(context);
            },
          ),
        ],
      ),
    ),
  );
}
