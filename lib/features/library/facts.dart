import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/fmt.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/scope.dart';
import '../../services/document_facts.dart';
import '../../widgets/common.dart';

class DocumentFactsCard extends StatelessWidget {
  final LifeItem item;
  const DocumentFactsCard({super.key, required this.item});

  static DateTime reminderTime(DateTime due, DateTime now) {
    for (final day in [due.day - 1, due.day]) {
      final time = DateTime(due.year, due.month, day, 9);
      if (time.isAfter(now)) return time;
    }
    return now.add(const Duration(hours: 1));
  }

  @override
  Widget build(BuildContext context) => StateRefresher(
    builder: (context, state) {
      final due = item.due;
      final now = DateTime.now();
      final waiting =
          due != null && !due.isBefore(DateTime(now.year, now.month, now.day));
      final reminded = state.reminders.any((r) => r.itemId == item.id);
      return AppCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            _row(
              context,
              icon: Symbols.event_rounded,
              label: t(context, 'due'),
              value: due == null ? t(context, 'noDate') : Fmt.dayMonthYear(due),
              onTap: () => _editDue(context),
              onClear: due == null
                  ? null
                  : () {
                      item.due = null;
                      state.updateItem(item);
                    },
            ),
            if (waiting) ...[
              const SizedBox(height: 10),
              PrimaryButton(
                label: t(
                  context,
                  reminded ? 'reminderSaved' : 'remindDayBefore',
                ),
                icon: reminded
                    ? Symbols.check_rounded
                    : Symbols.alarm_add_rounded,
                solid: !reminded,
                onTap: reminded
                    ? () => Navigator.pushNamed(context, '/reminders-page')
                    : () => state.addReminder(
                        '${item.title} · ${t(context, 'due')} '
                        '${Fmt.dayMonthYear(due)}',
                        reminderTime(due, now),
                        itemId: item.id,
                      ),
              ),
            ],
            const Divider(height: 22),
            _row(
              context,
              icon: Symbols.payments_rounded,
              label: t(context, 'amountL'),
              value: item.amount == null
                  ? '–'
                  : Fmt.money(item.amount!, item.currency),
              onTap: () => _editAmount(context),
              onClear: item.amount == null
                  ? null
                  : () {
                      item.amount = null;
                      state.updateItem(item);
                    },
            ),
          ],
        ),
      );
    },
  );

  Widget _row(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
    VoidCallback? onClear,
  }) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(20),
    child: Row(
      children: [
        IconDisc(icon: icon, color: AppColors.accentSoft, size: 44),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppText.caption),
              Text(value, style: AppText.cardTitle),
            ],
          ),
        ),
        if (onClear == null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Icon(
              Symbols.edit_rounded,
              size: 20,
              color: AppColors.textFaint,
            ),
          )
        else
          IconButton(
            onPressed: onClear,
            tooltip: t(context, 'removeA'),
            icon: Icon(
              Symbols.close_rounded,
              size: 20,
              color: AppColors.textSecondary,
            ),
          ),
      ],
    ),
  );

  Future<void> _editDue(BuildContext context) async {
    final state = AppScope.of(context);
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: item.due ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 30),
    );
    if (date == null) return;
    item.due = date;
    state.updateItem(item);
  }

  Future<void> _editAmount(BuildContext context) async {
    final state = AppScope.of(context);
    var amount = item.amount?.toStringAsFixed(2) ?? '';
    var currency = item.currency ?? '';
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(t(context, 'amountL'), style: AppText.sectionHeading),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: amount,
              autofocus: true,
              style: AppText.bodyStrong,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(hintText: t(context, 'amountL')),
              onChanged: (text) => amount = text,
            ),
            const SizedBox(height: 10),
            TextFormField(
              initialValue: currency,
              style: AppText.bodyStrong,
              maxLength: 4,
              decoration: InputDecoration(
                hintText: t(context, 'currencyL'),
                counterText: '',
              ),
              onChanged: (text) => currency = text,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(t(context, 'cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(t(context, 'save')),
          ),
        ],
      ),
    );
    if (saved != true) return;
    item
      ..amount = DocumentFacts.parseAmount(amount)
      ..currency = currency.trim().isEmpty ? null : currency.trim();
    state.updateItem(item);
  }
}
