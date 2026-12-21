import 'package:flutter/material.dart' hide RepeatMode;
import 'package:material_symbols_icons/symbols.dart';

import '../../core/fmt.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/scope.dart';
import '../../widgets/common.dart';
import 'alerts_card.dart';

String _repeatLabel(BuildContext context, RepeatMode m) {
  switch (m) {
    case RepeatMode.never:
      return t(context, 'never');
    case RepeatMode.daily:
      return t(context, 'daily');
    case RepeatMode.weekly:
      return t(context, 'weekly');
    case RepeatMode.monthly:
      return t(context, 'monthly');
  }
}

class RemindersPage extends StatelessWidget {
  const RemindersPage({super.key});

  @override
  Widget build(BuildContext context) {
    return StateRefresher(
      builder: (context, state) {
        final list = state.upcomingReminders;
        final past = state.pastReminders;
        return GlowScaffold(
          body: SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
              children: [
                TopBar(title: t(context, 'remindersT')),
                const SizedBox(height: 10),
                if (list.isNotEmpty) const AlertsCard(),
                if (list.isEmpty && past.isEmpty)
                  EmptyState(
                    icon: Symbols.alarm_rounded,
                    title: t(context, 'noReminders'),
                    message: t(context, 'noRemindersHint'),
                  ),
                for (final reminder in list) _tile(context, state, reminder),
                if (past.isNotEmpty) ...[
                  SectionHeader(t(context, 'earlierL'), count: past.length),
                  for (final reminder in past)
                    Opacity(
                      opacity: 0.6,
                      child: _tile(context, state, reminder),
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _tile(BuildContext context, AppState state, Reminder reminder) {
    final time = reminder.next() ?? reminder.when;
    final details = [
      '${Fmt.weekdayName(time)}, ${Fmt.dayMonthYear(time)}',
      Fmt.time12(time),
      if (reminder.repeat != RepeatMode.never)
        _repeatLabel(context, reminder.repeat),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
        child: Row(
          children: [
            const IconDisc(icon: Symbols.alarm_rounded, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(reminder.title, style: AppText.cardTitle),
                  const SizedBox(height: 2),
                  Text(details.join(' · '), style: AppText.caption),
                ],
              ),
            ),
            IconButton(
              onPressed: () => state.deleteReminder(reminder.id),
              tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
              icon: Icon(
                Symbols.close_rounded,
                size: 20,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
