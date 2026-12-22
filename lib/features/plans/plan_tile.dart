import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../services/plans/plan.dart';
import '../../services/plans/plan_service.dart';
import '../../widgets/common.dart';

String planName(BuildContext context, Plan plan) => t(context, switch (plan) {
  Plan.open => 'planOpen',
  Plan.none => 'planSee',
  Plan.monthly => 'planMonthly',
  Plan.yearly => 'planYearly',
  Plan.lifetime => 'planLifetime',
});

class PlanTile extends StatelessWidget {
  final PlanService plans;
  const PlanTile({super.key, required this.plans});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: plans,
    builder: (context, _) => GlassRow(
      icon: Symbols.workspace_premium_rounded,
      label: 'Auvia Pro',
      onTap: () => Navigator.pushNamed(context, '/plans'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (plans.status case final status?)
            Text(
              status.trial
                  ? t(context, 'planTrial')
                  : planName(context, status.plan),
              style: AppText.caption.copyWith(color: AppColors.accentSoft),
            ),
          const SizedBox(width: 6),
          Icon(Symbols.chevron_right_rounded, color: AppColors.textFaint),
        ],
      ),
    ),
  );
}
