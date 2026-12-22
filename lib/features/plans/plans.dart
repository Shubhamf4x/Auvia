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
import 'plan_card.dart';
import 'plan_tile.dart';
import 'trophy.dart';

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
  static const _order = [Plan.yearly, Plan.monthly, Plan.lifetime];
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
    return Scaffold(
      backgroundColor: AppColors.isLight ? AppColors.surface : AppColors.bg,
      body: SafeArea(
        child: plans == null
            ? const TopBar()
            : ListenableBuilder(
                listenable: plans,
                builder: (context, _) => _page(context, plans),
              ),
      ),
    );
  }

  Widget _page(BuildContext context, PlanService plans) {
    final status = plans.status;
    final plan = status?.plan;
    final open = plan == Plan.open;
    final offers = open ? _comingOffers : plans.offers;
    final shown = [
      for (final each in _order)
        if (offers[each] case final offer?
            when plan != null && plan != Plan.lifetime && plan != each)
          offer,
    ];
    final chosen = open
        ? null
        : shown.where((offer) => offer.plan == _chosen).firstOrNull ??
              shown.firstOrNull;
    final problem = status == null
        ? 'errNetwork'
        : shown.isEmpty && plan != Plan.lifetime
        ? 'planStore'
        : null;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.isGate)
                  const SizedBox(height: 20)
                else
                  const TopBar(),
                const Center(child: Trophy(height: 136)),
                const SizedBox(height: 20),
                _title(context),
                const SizedBox(height: 6),
                if (status != null) ..._summary(context, status),
                const SizedBox(height: 20),
                for (final offer in shown) ...[
                  PlanCard(
                    offer: offer,
                    monthly: offers[Plan.monthly],
                    chosen: offer == chosen,
                    onTap: open
                        ? null
                        : () => setState(() => _chosen = offer.plan),
                  ),
                  const SizedBox(height: 12),
                ],
                if (problem != null)
                  plans.looked
                      ? _centered(t(context, problem), AppText.body)
                      : const Center(child: CircularProgressIndicator()),
                if (chosen != null &&
                    (chosen.plan.renews || (plan?.renews ?? false)))
                  _centered(_terms(context, chosen), AppText.caption),
                const SizedBox(height: 20),
                ..._features(context),
                if (status != null && !open) _storeLink(context, plans, status),
                if (widget.isGate) const AccountSection(compact: true),
              ],
            ),
          ),
        ),
        _footer(context, plans, chosen, canRetry: problem != null),
      ],
    );
  }

  Widget _centered(String text, TextStyle style) =>
      Text(text, style: style, textAlign: TextAlign.center);

  Widget _title(BuildContext context) {
    final style = AppText.pageTitle.copyWith(fontWeight: FontWeight.w700);
    return Text.rich(
      TextSpan(
        text: 'Auvia ',
        children: [
          TextSpan(
            text: 'Pro',
            style: TextStyle(
              color: AppColors.textPrimary.withValues(alpha: 0.55),
            ),
          ),
        ],
      ),
      style: style,
      textAlign: TextAlign.center,
    );
  }

  List<Widget> _summary(BuildContext context, PlanStatus status) {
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
    return [
      if (plan.isPaid)
        _centered(
          [
            planName(context, plan),
            if (trial) t(context, 'planTrial'),
          ].join(' · '),
          AppText.bodyStrong,
        ),
      if (detail != null) _centered(detail, AppText.body),
    ];
  }

  String _terms(BuildContext context, Offer chosen) => [
    if (chosen.freeDays > 0)
      t(context, 'planTrialTerms')
          .replaceAll('{days}', '${chosen.freeDays}')
          .replaceAll('{price}', chosen.price),
    t(context, chosen.plan.renews ? 'planTerms' : 'planKeep'),
  ].join('\n');

  List<Widget> _features(BuildContext context) => [
    for (final key in const ['planAi', 'planBackup', 'planTools'])
      Padding(
        padding: const EdgeInsets.only(bottom: 10, left: 4, right: 4),
        child: Row(
          children: [
            Icon(Symbols.check_rounded, size: 19, color: AppColors.textPrimary),
            const SizedBox(width: 10),
            Expanded(child: Text(t(context, key), style: AppText.body)),
          ],
        ),
      ),
    const SizedBox(height: 6),
  ];

  Widget _storeLink(
    BuildContext context,
    PlanService plans,
    PlanStatus status,
  ) => status.plan.isPaid
      ? TextButton(
          onPressed: () =>
              launchUrl(_subscriptions, mode: LaunchMode.externalApplication),
          child: Text(t(context, 'planManage')),
        )
      : TextButton(
          onPressed: plans.busy ? null : plans.restore,
          child: Text(t(context, 'planRestore')),
        );

  Widget _footer(
    BuildContext context,
    PlanService plans,
    Offer? chosen, {
    required bool canRetry,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (plans.message case final message?) ...[
          _centered(t(context, message), AppText.bodyStrong),
          if (plans.problem case final problem?)
            _centered(problem, AppText.caption),
          const SizedBox(height: 10),
        ],
        if (chosen != null)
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
          )
        else if (canRetry && plans.looked)
          PrimaryButton(label: t(context, 'tryAgain'), onTap: plans.loadOffers),
      ],
    ),
  );
}
