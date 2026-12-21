import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/fmt.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/scope.dart';
import '../../widgets/common.dart';
import '../library/item_detail.dart';

DateTime _monthOf(DateTime date) => DateTime(date.year, date.month);
DateTime _shift(DateTime month, int by) =>
    DateTime(month.year, month.month + by);

class SpendingScreen extends StatefulWidget {
  const SpendingScreen({super.key});

  @override
  State<SpendingScreen> createState() => _SpendingScreenState();
}

class _SpendingScreenState extends State<SpendingScreen> {
  static const _shown = 6;

  final _today = _monthOf(DateTime.now());
  late DateTime _month = _today;
  late DateTime _last = _today;
  String? _currency;
  bool _chosen = false;

  void _select(DateTime month) => setState(() {
    _month = month;
    if (month.isAfter(_last)) _last = month;
    if (month.isBefore(_shift(_last, 1 - _shown))) {
      _last = _shift(month, _shown - 1);
    }
  });

  @override
  Widget build(BuildContext context) => StateRefresher(
    builder: (context, state) => GlowScaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 8, 20, bottomInset(context)),
          children: [
            TopBar(title: t(context, 'spendingT')),
            const SizedBox(height: 14),
            ..._content(context, state),
          ],
        ),
      ),
    ),
  );

  List<Widget> _content(BuildContext context, AppState state) {
    final bills = state.spending;
    if (bills.isEmpty) {
      return [
        EmptyState(
          icon: Symbols.payments_rounded,
          title: t(context, 'spendingT'),
          message: t(context, 'noSpending'),
        ),
        const SizedBox(height: 14),
        PrimaryButton(
          label: t(context, 'scan'),
          icon: Symbols.document_scanner_rounded,
          onTap: () => Navigator.pushNamed(context, '/scan'),
        ),
      ];
    }

    final uses = <String?, int>{};
    for (final bill in bills) {
      uses.update(bill.currency, (count) => count + 1, ifAbsent: () => 1);
    }
    final currencies = uses.keys.toList()
      ..sort((a, b) => uses[b]!.compareTo(uses[a]!));
    final currency = _chosen && uses.containsKey(_currency)
        ? _currency
        : currencies.first;

    final months = <DateTime, double>{};
    final categories = <String, double>{};
    final shown = <LifeItem>[];
    for (final bill in bills.where((bill) => bill.currency == currency)) {
      final month = _monthOf(bill.spentOn ?? bill.createdAt);
      months.update(
        month,
        (sum) => sum + bill.amount!,
        ifAbsent: () => bill.amount!,
      );
      if (month != _month) continue;
      shown.add(bill);
      categories.update(
        bill.category,
        (sum) => sum + bill.amount!,
        ifAbsent: () => bill.amount!,
      );
    }
    final total = months[_month] ?? 0;
    final parts = categories.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return [
      if (currencies.length > 1) ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in currencies)
              PillChip(
                label: option ?? t(context, 'amountL'),
                selected: option == currency,
                onTap: () => setState(() {
                  _currency = option;
                  _chosen = true;
                }),
              ),
          ],
        ),
        const SizedBox(height: 14),
      ],
      AppCard(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => _select(_shift(_month, -1)),
                  tooltip: _name(_shift(_month, -1)),
                  icon: Icon(
                    Symbols.chevron_left_rounded,
                    color: AppColors.textPrimary,
                  ),
                ),
                Expanded(
                  child: Text(
                    _name(_month),
                    textAlign: TextAlign.center,
                    style: AppText.label,
                  ),
                ),
                IconButton(
                  onPressed: _month.isBefore(_today)
                      ? () => _select(_shift(_month, 1))
                      : null,
                  tooltip: _name(_shift(_month, 1)),
                  icon: Icon(
                    Symbols.chevron_right_rounded,
                    color: _month.isBefore(_today)
                        ? AppColors.textPrimary
                        : AppColors.border,
                  ),
                ),
              ],
            ),
            FittedBox(
              child: Text(Fmt.money(total, currency), style: AppText.display),
            ),
            const SizedBox(height: 20),
            _MonthBars(
              months: [for (var i = _shown - 1; i >= 0; i--) _shift(_last, -i)],
              totals: months,
              selected: _month,
              currency: currency,
              onSelect: _select,
            ),
          ],
        ),
      ),
      if (parts.isNotEmpty) ...[
        SectionHeader(t(context, 'categories')),
        AppCard(
          child: Column(
            spacing: 14,
            children: [
              for (final part in parts)
                _CategoryBar(
                  name: part.key,
                  value: Fmt.money(part.value, currency),
                  share: part.value / parts.first.value,
                ),
            ],
          ),
        ),
        SectionHeader(t(context, 'tReceipts'), count: shown.length),
        for (final bill in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              padding: const EdgeInsets.all(12),
              onTap: () => openItem(context, bill),
              child: Row(
                children: [
                  IconDisc(
                    icon: ItemTypeBadge.icon(bill.type),
                    color: ItemTypeBadge.color(bill.type),
                    imagePath: bill.imagePath,
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          bill.title,
                          style: AppText.cardTitle,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          Fmt.dayMonthYear(bill.spentOn ?? bill.createdAt),
                          style: AppText.caption,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    Fmt.money(bill.amount!, bill.currency),
                    style: AppText.cardTitle,
                  ),
                ],
              ),
            ),
          ),
      ],
    ];
  }

  static String _name(DateTime month) =>
      '${Fmt.fullMonths[month.month - 1]} ${month.year}';
}

class _MonthBars extends StatelessWidget {
  final List<DateTime> months;
  final Map<DateTime, double> totals;
  final DateTime selected;
  final String? currency;
  final ValueChanged<DateTime> onSelect;

  const _MonthBars({
    required this.months,
    required this.totals,
    required this.selected,
    required this.currency,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    const height = 120.0;
    final highest = months
        .map((month) => totals[month] ?? 0)
        .fold(0.0, math.max);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final month in months)
          Expanded(
            child: Semantics(
              button: true,
              selected: month == selected,
              label:
                  '${Fmt.fullMonths[month.month - 1]}, '
                  '${Fmt.money(totals[month] ?? 0, currency)}',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelect(month),
                child: Column(
                  children: [
                    SizedBox(
                      height: height,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          width: 24,
                          height: highest == 0
                              ? 2
                              : math.max(
                                  2,
                                  height * (totals[month] ?? 0) / highest,
                                ),
                          decoration: BoxDecoration(
                            color: month == selected
                                ? AppColors.accentSoft
                                : AppColors.accentSoft.withValues(alpha: 0.35),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Divider(height: 1, color: AppColors.border),
                    const SizedBox(height: 8),
                    Text(
                      Fmt.months[month.month - 1],
                      style: AppText.caption.copyWith(
                        color: month == selected
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _CategoryBar extends StatelessWidget {
  final String name;
  final String value;
  final double share;
  const _CategoryBar({
    required this.name,
    required this.value,
    required this.share,
  });

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: AppText.bodyStrong,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 10),
          Text(value, style: AppText.bodyStrong),
        ],
      ),
      const SizedBox(height: 7),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: share,
          minHeight: 8,
          color: AppColors.accentSoft,
          backgroundColor: AppColors.accentSoft.withValues(alpha: 0.12),
        ),
      ),
    ],
  );
}
