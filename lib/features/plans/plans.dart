import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/fmt.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/scope.dart';
import '../../services/plans/plan.dart';
import '../../services/plans/plan_service.dart';
import '../../services/plans/play_shop.dart';
import '../../widgets/common.dart';
import '../account/account_section.dart';
import 'plan_tile.dart';

class PlansScreen extends StatefulWidget {
  final bool isGate;
  const PlansScreen({super.key, this.isGate = false});

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  static const _comingOffers = <Plan, Offer>{
    Plan.monthly: (plan: Plan.monthly, price: '₹79', amount: 79, freeDays: 0),
    Plan.yearly: (plan: Plan.yearly, price: '₹499', amount: 499, freeDays: 0),
    Plan.lifetime: (
      plan: Plan.lifetime,
      price: '₹999',
      amount: 999,
      freeDays: 0,
    ),
  };
  static final _subscriptions = Uri.https(
    'play.google.com',
    '/store/account/subscriptions',
    {'package': 'com.auvia.app'},
  );

  Plan _chosen = Plan.yearly;

  PlanService? get _plans => AppScope.of(context).plans;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _plans?.loadOffers());
  }

  @override
  Widget build(BuildContext context) {
    final plans = _plans;
    return GlowScaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 8, 20, bottomInset(context)),
          children: [
            if (!widget.isGate) const TopBar(title: 'Auvia Pro'),
            const SizedBox(height: 22),
            if (plans != null)
              ListenableBuilder(
                listenable: plans,
                builder: (context, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _content(context, plans),
                ),
              ),
            if (widget.isGate) const AccountSection(),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, PlanService plans) {
    final status = plans.status;
    if (status == null) {
      return [
        if (!plans.looked)
          const Center(child: CircularProgressIndicator())
        else ...[
          Text(
            t(context, 'errNetwork'),
            style: AppText.body,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          PrimaryButton(label: t(context, 'tryAgain'), onTap: plans.loadOffers),
        ],
      ];
    }

    final open = status.plan == Plan.open;
    final offers = open ? _comingOffers : plans.offers;
    final shown = [
      for (final plan in Plan.forSale)
        if (offers[plan] case final offer?
            when status.plan != Plan.lifetime && plan != status.plan)
          offer,
    ];
    final chosen =
        shown.where((offer) => offer.plan == _chosen).firstOrNull ??
        shown.firstOrNull;

    return [
      _statusCard(context, status),
      const SizedBox(height: 20),
      for (final (icon, key) in const [
        (Symbols.auto_awesome_rounded, 'planAi'),
        (Symbols.cloud_done_rounded, 'planBackup'),
        (Symbols.folder_open_rounded, 'planTools'),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 12, left: 4, right: 4),
          child: Row(
            children: [
              Icon(icon, size: 21, color: AppColors.accentSoft),
              const SizedBox(width: 12),
              Expanded(child: Text(t(context, key), style: AppText.body)),
            ],
          ),
        ),
      const SizedBox(height: 8),
      for (final offer in shown) ...[
        _offerCard(
          context,
          offer,
          offers[Plan.monthly],
          chosen: !open && offer == chosen,
          onTap: open ? null : () => setState(() => _chosen = offer.plan),
        ),
        const SizedBox(height: 10),
      ],
      if (plans.message case final message?) ...[
        const SizedBox(height: 6),
        Text(
          t(context, message),
          style: AppText.bodyStrong,
          textAlign: TextAlign.center,
        ),
        if (plans.problem case final problem?)
          Text(problem, style: AppText.caption, textAlign: TextAlign.center),
      ],
      if (!open) ..._actions(context, plans, status, chosen),
    ];
  }

  List<Widget> _actions(
    BuildContext context,
    PlanService plans,
    PlanStatus status,
    Offer? chosen,
  ) => [
    const SizedBox(height: 8),
    if (chosen != null) ...[
      PrimaryButton(
        label: chosen.freeDays > 0
            ? t(context, 'planStart')
            : '${t(context, 'continueL')} · ${chosen.price}',
        leading: plans.busy
            ? SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.onPill,
                ),
              )
            : null,
        onTap: plans.busy ? null : () => plans.buy(chosen.plan),
      ),
      const SizedBox(height: 12),
      if (chosen.plan.renews || status.plan.renews)
        Text(
          [
            if (chosen.freeDays > 0) _filled('planTrialTerms', chosen),
            t(context, chosen.plan.renews ? 'planTerms' : 'planKeep'),
          ].join('\n'),
          style: AppText.caption,
          textAlign: TextAlign.center,
        ),
    ] else if (status.plan != Plan.lifetime && plans.looked) ...[
      Text(
        t(context, 'planStore'),
        style: AppText.body,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 16),
      PrimaryButton(label: t(context, 'tryAgain'), onTap: plans.loadOffers),
    ] else if (!plans.looked)
      const Center(child: CircularProgressIndicator()),
    if (status.plan.isPaid)
      TextButton(
        onPressed: () =>
            launchUrl(_subscriptions, mode: LaunchMode.externalApplication),
        child: Text(t(context, 'planManage')),
      )
    else
      TextButton(
        onPressed: plans.busy ? null : plans.restore,
        child: Text(t(context, 'planRestore')),
      ),
  ];

  String _filled(String key, Offer offer) => t(context, key)
      .replaceAll('{days}', '${offer.freeDays}')
      .replaceAll('{price}', offer.price);

  Widget _statusCard(BuildContext context, PlanStatus status) {
    final PlanStatus(:plan, :until, :renews, :trial) = status;
    final detail = switch (plan) {
      Plan.open => t(context, 'planOpenD'),
      Plan.none => t(context, 'planNeeded'),
      Plan.lifetime => t(context, 'planLifetimeD'),
      _ when until != null =>
        '${t(context, renews ? 'planRenews' : 'planEnds')} '
            '${Fmt.dayMonthYear(until)}',
      _ => null,
    };
    return AppCard(
      child: Row(
        children: [
          IconDisc(
            icon: Symbols.workspace_premium_rounded,
            color: AppColors.accentSoft,
            size: 52,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    plan == Plan.none ? 'Auvia Pro' : planName(context, plan),
                    if (trial) t(context, 'planTrial'),
                  ].join(' · '),
                  style: AppText.cardTitle,
                ),
                if (detail != null) ...[
                  const SizedBox(height: 2),
                  Text(detail, style: AppText.body),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _offerCard(
    BuildContext context,
    Offer offer,
    Offer? monthly, {
    required bool chosen,
    required VoidCallback? onTap,
  }) {
    final yearOfMonths = (monthly?.amount ?? 0) * 12;
    final saving = offer.plan == Plan.yearly && yearOfMonths > offer.amount
        ? ((1 - offer.amount / yearOfMonths) * 100).floor()
        : 0;
    return Semantics(
      selected: chosen,
      child: AppCard(
        onTap: onTap,
        color: chosen ? AppColors.accentSoft.withValues(alpha: 0.14) : null,
        child: Row(
          children: [
            if (onTap != null) ...[
              Icon(
                chosen
                    ? Symbols.radio_button_checked_rounded
                    : Symbols.radio_button_unchecked_rounded,
                color: chosen ? AppColors.accentSoft : AppColors.textFaint,
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(planName(context, offer.plan), style: AppText.cardTitle),
                  const SizedBox(height: 2),
                  Text(
                    t(context, switch (offer.plan) {
                      Plan.monthly => 'planMonthlyD',
                      Plan.yearly => 'planYearlyD',
                      _ => 'planLifetimeD',
                    }),
                    style: AppText.caption,
                  ),
                  if (offer.freeDays > 0)
                    Text(
                      _filled('planDays', offer),
                      style: AppText.label.copyWith(
                        color: AppColors.accentSoft,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(offer.price, style: AppText.sectionHeading),
                if (saving > 0)
                  Text(
                    '−$saving%',
                    style: AppText.label.copyWith(color: AppColors.accentSoft),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
