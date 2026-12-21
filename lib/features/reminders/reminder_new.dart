import 'package:flutter/material.dart' hide RepeatMode;
import 'package:material_symbols_icons/symbols.dart';

import '../../core/fmt.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/scope.dart';
import '../../widgets/common.dart';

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

class ReminderNewScreen extends StatefulWidget {
  final String? prefilledTitle;
  const ReminderNewScreen({super.key, this.prefilledTitle});

  @override
  State<ReminderNewScreen> createState() => _ReminderNewScreenState();
}

class _ReminderNewScreenState extends State<ReminderNewScreen> {
  late final TextEditingController _title;
  DateTime _when = DateTime.now()
      .add(const Duration(days: 1))
      .copyWith(hour: 10, minute: 0);
  RepeatMode _repeat = RepeatMode.never;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.prefilledTitle ?? '');
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
    );
    if (d == null) return;
    if (!mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_when),
    );
    if (t == null) return;
    setState(() {
      _when = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    });
  }

  void _save() {
    if (_saving) return;
    final state = AppScope.of(context);
    if (_title.text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t(context, 'reminderTitle'))));
      return;
    }
    setState(() => _saving = true);
    state.addReminder(_title.text.trim(), _when, repeat: _repeat);
    Navigator.pop(context);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t(context, 'reminderSaved'))));
  }

  @override
  Widget build(BuildContext context) {
    return GlowScaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            TopBar(title: t(context, 'remindersT')),
            const SizedBox(height: 16),

            Text(t(context, 'reminderTitle'), style: AppText.label),
            const SizedBox(height: 8),
            TextField(
              controller: _title,
              autofocus: widget.prefilledTitle == null,
              style: AppText.bodyStrong,
              decoration: const InputDecoration(
                hintText: 'Pay electricity bill',
              ),
            ),

            const SizedBox(height: 20),
            Text(t(context, 'dateL'), style: AppText.label),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _dateChip(t(context, 'today'), 0),
                _dateChip(t(context, 'tomorrow'), 1),
                _dateChip(t(context, 'weekly'), _daysUntil(5)),
              ],
            ),
            const SizedBox(height: 10),
            GlassRow(
              icon: Symbols.calendar_today_rounded,
              label: '${Fmt.weekdayName(_when)} · ${Fmt.dateWithTime(_when)}',
              onTap: _pickDate,
            ),

            const SizedBox(height: 20),
            Text(t(context, 'repeat'), style: AppText.label),
            const SizedBox(height: 8),
            GlassRow(
              icon: Symbols.repeat_rounded,
              label: _repeatLabel(context, _repeat),
              onTap: _pickRepeat,
              trailing: Icon(
                Symbols.chevron_right_rounded,
                color: AppColors.textSecondary,
              ),
            ),

            const SizedBox(height: 28),
            PrimaryButton(
              label: t(context, 'saveReminder'),
              icon: Symbols.alarm_rounded,
              onTap: _save,
            ),
          ],
        ),
      ),
    );
  }

  int _daysUntil(int weekday) {
    final now = DateTime.now().weekday;
    return (weekday - now) % 7 == 0 ? 7 : (weekday - now) % 7;
  }

  Widget _dateChip(String label, int offsetDays) {
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day + offsetDays);
    return PillChip(
      label: label,
      selected:
          _when.year == day.year &&
          _when.month == day.month &&
          _when.day == day.day,
      onTap: () => setState(
        () => _when = DateTime(
          day.year,
          day.month,
          day.day,
          _when.hour,
          _when.minute,
        ),
      ),
    );
  }

  Future<void> _pickRepeat() async {
    final choice = await showModalBottomSheet<RepeatMode>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 14),
            Text(t(context, 'repeat'), style: AppText.sectionHeading),
            SizedBox(height: 8),
            ...RepeatMode.values.map(
              (m) => ListTile(
                title: Text(
                  _repeatLabel(context, m),
                  style: AppText.bodyStrong,
                ),
                trailing: m == _repeat
                    ? Icon(Symbols.check_rounded, color: AppColors.accentSoft)
                    : null,
                onTap: () => Navigator.pop(ctx, m),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (choice != null) setState(() => _repeat = choice);
  }
}
