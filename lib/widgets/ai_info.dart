import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../services/ai/ai_engine.dart';

String aiErrorText(BuildContext context, AiFailure reason) =>
    t(context, switch (reason) {
      AiFailure.noInternet => 'errNetwork',
      AiFailure.unconfirmed => 'openLink',
      AiFailure.busy => 'aiBusy',
      AiFailure.crowded => 'aiCrowded',
      AiFailure.plan => 'planNeeded',
      AiFailure.failed => 'aiFailed',
    });

Future<void> showAiInfoSheet(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => SingleChildScrollView(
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
        Text(t(context, 'aiPrivacyL'), style: AppText.pageTitle),
        const SizedBox(height: 10),
        Text(t(context, 'aiPrivacy'), style: AppText.body),
      ],
    ),
  ),
);
