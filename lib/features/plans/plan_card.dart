import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../services/plans/plan.dart';
import '../../services/plans/play_shop.dart';
import 'plan_tile.dart';

class PlanCard extends StatelessWidget {
  static const _radius = 22.0;

  final Offer offer;
  final Offer? monthly;
  final bool chosen;
  final VoidCallback? onTap;

  const PlanCard({
    super.key,
    required this.offer,
    required this.monthly,
    required this.chosen,
    required this.onTap,
  });

  int get _saving {
    final yearOfMonths = (monthly?.amount ?? 0) * 12;
    if (offer.plan != Plan.yearly || yearOfMonths <= offer.amount) return 0;
    return ((1 - offer.amount / yearOfMonths) * 100).floor();
  }

  @override
  Widget build(BuildContext context) {
    final saving = _saving;
    return Semantics(
      selected: chosen,
      child: saving == 0
          ? _card(context, saving)
          : Stack(
              children: [
                PositionedDirectional(
                  top: 0,
                  end: 0,
                  child: _tab(context, saving),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: _card(context, saving),
                ),
              ],
            ),
    );
  }

  Widget _tab(BuildContext context, int saving) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.pill,
      borderRadius: BorderRadius.circular(_radius - 6),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 32),
      child: MediaQuery.withNoTextScaling(
        child: Text(
          t(context, 'planSave').replaceAll('{n}', '$saving'),
          style: AppText.caption.copyWith(
            height: 1.3,
            fontWeight: FontWeight.w600,
            color: AppColors.onPill,
          ),
        ),
      ),
    ),
  );

  Widget _card(BuildContext context, int saving) => Material(
    color: AppColors.surface,
    elevation: AppColors.isLight ? 3 : 0,
    shadowColor: const Color(0x333A3570),
    surfaceTintColor: Colors.transparent,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(_radius),
      side: BorderSide(
        color: chosen ? AppColors.accent : AppColors.borderSoft,
        width: chosen ? 1.6 : 1,
      ),
    ),
    child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 76),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Row(
            children: [
              Expanded(child: _name(context, saving)),
              const SizedBox(width: 12),
              _price(context),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _name(BuildContext context, int saving) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        planName(context, offer.plan),
        style: AppText.sectionHeading.copyWith(fontWeight: FontWeight.w700),
      ),
      if (saving > 0)
        Text(
          '12 × ${monthly!.price}',
          style: AppText.label.copyWith(
            color: AppColors.textFaint,
            decoration: TextDecoration.lineThrough,
          ),
        ),
      if (offer.freeDays > 0)
        Text(
          t(context, 'planDays').replaceAll('{days}', '${offer.freeDays}'),
          style: AppText.label,
        ),
      if (!offer.plan.renews)
        Text(t(context, 'planLifetimeD'), style: AppText.label),
    ],
  );

  Widget _price(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Text(
        offer.price,
        style: AppText.sectionHeading.copyWith(fontWeight: FontWeight.w700),
      ),
      if (offer.plan.renews)
        Text(
          t(
            context,
            offer.plan == Plan.yearly ? 'planPerYear' : 'planPerMonth',
          ),
          style: AppText.caption,
        ),
    ],
  );
}
