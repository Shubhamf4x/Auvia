import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/fmt.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/scope.dart';
import '../../widgets/common.dart';

class TaskNewScreen extends StatefulWidget {
  const TaskNewScreen({super.key});

  @override
  State<TaskNewScreen> createState() => _TaskNewScreenState();
}

class _TaskNewScreenState extends State<TaskNewScreen> {
  final _title = TextEditingController();
  TaskPriority _priority = TaskPriority.normal;
  int _dayOffset = 0;
  DateTime? _customDate;
  TimeOfDay _time = const TimeOfDay(hour: 17, minute: 0);
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  DateTime? get _due {
    if (_dayOffset == -1) return null;
    DateTime day;
    if (_dayOffset == -2 && _customDate != null) {
      day = DateTime(_customDate!.year, _customDate!.month, _customDate!.day);
    } else {
      final now = DateTime.now();
      day = DateTime(
        now.year,
        now.month,
        now.day,
      ).add(Duration(days: _dayOffset.clamp(0, 3650)));
    }
    return DateTime(day.year, day.month, day.day, _time.hour, _time.minute);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: _time);
    if (t != null) setState(() => _time = t);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _customDate ?? now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 730)),
    );
    if (d == null) return;
    setState(() {
      _customDate = d;
      _dayOffset = -2;
    });
  }

  void _save() {
    if (_saving) return;
    if (_title.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a task title')),
      );
      return;
    }
    setState(() => _saving = true);
    final state = AppScope.of(context);
    state.addTask(_title.text.trim(), priority: _priority, due: _due);
    Navigator.pop(context);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t(context, 'taskAdded'))));
  }

  @override
  Widget build(BuildContext context) {
    return GlowScaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            TopBar(title: t(context, 'newTask')),
            const SizedBox(height: 16),
            Text(t(context, 'taskTitle'), style: AppText.label),
            const SizedBox(height: 8),
            TextField(
              controller: _title,
              autofocus: true,
              style: AppText.bodyStrong,
              decoration: const InputDecoration(hintText: 'Submit application'),
            ),
            const SizedBox(height: 20),
            Text(t(context, 'priority'), style: AppText.label),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _pChip(t(context, 'low'), TaskPriority.low),
                _pChip(t(context, 'normal'), TaskPriority.normal),
                _pChip(t(context, 'high'), TaskPriority.high),
              ],
            ),
            const SizedBox(height: 20),
            Text(t(context, 'due'), style: AppText.label),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _dChip(t(context, 'noDate'), -1),
                _dChip(t(context, 'today'), 0),
                _dChip(t(context, 'tomorrow'), 1),
                _dateChip(),
              ],
            ),
            if (_dayOffset != -1) ...[
              const SizedBox(height: 10),
              GlassRow(
                icon: Symbols.schedule_rounded,
                label: '${_dayLabel()} · ${_time.format(context)}',
                onTap: _pickTime,
                trailing: Icon(
                  Symbols.chevron_right_rounded,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 28),
            PrimaryButton(
              label: t(context, 'addTask'),
              icon: Symbols.check_rounded,
              onTap: _save,
            ),
            if (_due != null) ...[
              const SizedBox(height: 14),
              Center(
                child: Text(
                  'Due ${Fmt.dateWithTime(_due!)}',
                  style: AppText.caption.copyWith(color: AppColors.textFaint),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _pChip(String label, TaskPriority p) => PillChip(
    label: label,
    selected: _priority == p,
    onTap: () => setState(() => _priority = p),
  );

  Widget _dChip(String label, int offset) => PillChip(
    label: label,
    selected: _dayOffset == offset,
    onTap: () => setState(() => _dayOffset = offset),
  );

  Widget _dateChip() => PillChip(
    label: t(context, 'calendar'),
    icon: Symbols.calendar_month_rounded,
    selected: _dayOffset == -2,
    onTap: _pickDate,
  );

  String _dayLabel() {
    if (_dayOffset == -2 && _customDate != null) {
      return '${Fmt.weekdayName(_customDate!)}, ${Fmt.dayMonthYear(_customDate!)}';
    }
    if (_dayOffset == 0) return 'Today';
    return 'Tomorrow';
  }
}
