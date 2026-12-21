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

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

class TasksScreen extends StatefulWidget {
  final bool embedded;
  const TasksScreen({super.key, this.embedded = false});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  DateTime? _selected;
  int _weekOffset = 0;

  List<DateTime> _week() {
    final now = DateTime.now();
    final monday = now.day - (now.weekday - 1) + _weekOffset * 7;
    return List.generate(7, (i) => DateTime(now.year, now.month, monday + i));
  }

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final diff = DateTime.utc(d.year, d.month, d.day).difference(today).inDays;
    if (diff == 0) return t(context, 'today');
    if (diff == 1) return t(context, 'tomorrow');
    if (diff == -1) return 'Yesterday';
    return '${Fmt.weekdayName(d)}, ${Fmt.monthDay(d)}';
  }

  void _moveWeek(int by) => setState(() {
    _weekOffset += by;
    _selected = null;
  });

  @override
  Widget build(BuildContext context) {
    return StateRefresher(
      builder: (context, state) {
        final open = state.openTasks;
        final done = state.doneTasks;
        final today = <Task>[];
        final upcoming = <Task>[];
        final now = DateTime.now();
        final tomorrow = DateTime(now.year, now.month, now.day + 1);
        for (final task in open) {
          final due = task.dueTime;
          (due == null || due.isBefore(tomorrow) ? today : upcoming).add(task);
        }

        final selected = _selected;
        final filtered = selected == null
            ? const <Task>[]
            : (open
                  .where(
                    (task) =>
                        task.dueTime != null &&
                        _sameDay(task.dueTime!, selected),
                  )
                  .toList()
                ..sort((a, b) => a.dueTime!.compareTo(b.dueTime!)));

        final list = ListView(
          padding: EdgeInsets.fromLTRB(20, 8, 20, bottomInset(context) + 60),
          children: [
            _weekHeader(context),
            const SizedBox(height: 14),
            _WeekRings(
              week: _week(),
              selected: selected,
              tasks: state.tasks,
              onPick: (d) => setState(
                () => _selected = selected != null && _sameDay(selected, d)
                    ? null
                    : d,
              ),
            ),
            if (selected != null) ...[
              SectionHeader(
                _dayLabel(selected),
                action: t(context, 'seeAll'),
                onAction: () => setState(() => _selected = null),
              ),
              if (filtered.isEmpty)
                EmptyState(
                  icon: Symbols.event_available_rounded,
                  title: t(context, 'noOpenTasks'),
                )
              else
                ..._tiles(context, state, filtered),
            ] else ...[
              if (today.isEmpty && upcoming.isEmpty) ...[
                SectionHeader(t(context, 'today')),
                EmptyState(
                  icon: Symbols.check_circle_rounded,
                  title: t(context, 'allClear'),
                  message: t(context, 'noOpenTasks'),
                ),
              ],
              if (today.isNotEmpty) ...[
                SectionHeader(t(context, 'today'), count: today.length),
                ..._tiles(context, state, today),
              ],
              if (upcoming.isNotEmpty) ...[
                SectionHeader(t(context, 'upcoming'), count: upcoming.length),
                ..._tiles(context, state, upcoming, feature: today.isEmpty),
              ],
              if (done.isNotEmpty) ...[
                SectionHeader(t(context, 'completed'), count: done.length),
                ..._tiles(context, state, done, feature: false),
              ],
            ],
          ],
        );

        final body = SafeArea(
          bottom: false,
          child: Stack(
            children: [
              list,
              PositionedDirectional(
                end: 20,
                bottom: MediaQuery.paddingOf(context).bottom + 14,
                child: CircleButton(
                  icon: Symbols.add_rounded,
                  solid: true,
                  size: 58,
                  tooltip: t(context, 'newTask'),
                  onTap: () => Navigator.pushNamed(context, '/task-new'),
                ),
              ),
            ],
          ),
        );

        return widget.embedded ? body : GlowScaffold(body: body);
      },
    );
  }

  Widget _weekHeader(BuildContext context) {
    final week = _week();
    final first = week.first, last = week.last;
    final sameMonth = first.month == last.month;
    final title = sameMonth ? Fmt.fullMonths[first.month - 1] : '';
    final range = sameMonth
        ? '${first.day}-${last.day}'
        : '${Fmt.monthDay(first)} - ${Fmt.monthDay(last)}';
    return SizedBox(
      height: 60,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            onPressed: () => _moveWeek(-1),
            icon: const Icon(Symbols.chevron_left_rounded, size: 28),
          ),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                TextSpan(
                  text: sameMonth ? '$title ' : null,
                  children: [
                    TextSpan(
                      text: range,
                      style: TextStyle(
                        color: sameMonth
                            ? AppColors.textSecondary
                            : AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                maxLines: 1,
                style: AppText.pageTitle.copyWith(fontSize: 25),
              ),
            ),
          ),
          IconButton(
            onPressed: () => _moveWeek(1),
            icon: const Icon(Symbols.chevron_right_rounded, size: 28),
          ),
        ],
      ),
    );
  }

  List<Widget> _tiles(
    BuildContext context,
    AppState state,
    List<Task> tasks, {
    bool feature = true,
  }) => [
    for (var i = 0; i < tasks.length; i++)
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _TaskCard(
          key: ValueKey(tasks[i].id),
          task: tasks[i],
          featured: feature && i == 0,
          onToggle: () => state.toggleTask(tasks[i]),
          onDelete: () => state.deleteTask(tasks[i].id),
        ),
      ),
  ];
}

class _TaskCard extends StatelessWidget {
  final Task task;
  final bool featured;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  const _TaskCard({
    super.key,
    required this.task,
    required this.featured,
    required this.onToggle,
    required this.onDelete,
  });

  String _priority(BuildContext context) => switch (task.priority) {
    TaskPriority.high => t(context, 'highP'),
    TaskPriority.normal => t(context, 'normalP'),
    TaskPriority.low => t(context, 'lowP'),
  };

  String _due(BuildContext context) {
    final due = task.dueTime;
    if (due == null) return t(context, 'noDate');
    if (_sameDay(due, DateTime.now())) return Fmt.time12(due);
    return '${Fmt.monthDay(due)}, ${Fmt.time12(due)}';
  }

  @override
  Widget build(BuildContext context) {
    final fg = featured ? Colors.white : AppColors.textPrimary;
    final muted = featured
        ? Colors.white.withValues(alpha: 0.82)
        : AppColors.textSecondary;
    final high = task.priority == TaskPriority.high;

    final check = Semantics(
      container: true,
      button: true,
      checked: task.done,
      label: task.title,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onToggle,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: task.done ? AppColors.pill : Colors.transparent,
                border: Border.all(
                  color: task.done ? AppColors.pill : muted,
                  width: 1.5,
                ),
              ),
              child: task.done
                  ? Icon(
                      Symbols.check_rounded,
                      size: 18,
                      weight: 600,
                      color: AppColors.onPill,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );

    final delete = IconButton(
      onPressed: onDelete,
      tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
      icon: Icon(Symbols.close_rounded, size: 20, color: muted),
    );

    if (task.done) {
      return AppCard(
        padding: const EdgeInsets.fromLTRB(8, 5, 4, 5),
        child: Row(
          children: [
            check,
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                task.title,
                style: AppText.cardTitle.copyWith(
                  color: AppColors.textSecondary,
                  decoration: TextDecoration.lineThrough,
                  decorationColor: AppColors.textSecondary,
                ),
              ),
            ),
            delete,
          ],
        ),
      );
    }

    return AppCard(
      featured: featured,
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 8),
      child: Column(
        children: [
          Row(
            children: [
              if (featured)
                Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    high ? Symbols.priority_high_rounded : Symbols.bolt_rounded,
                    size: 23,
                    color: const Color(0xFF17141A),
                  ),
                )
              else
                IconDisc(
                  icon: high
                      ? Symbols.priority_high_rounded
                      : Symbols.task_alt_rounded,
                  color: high ? AppColors.warning : null,
                  size: 48,
                ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: AppText.cardTitle.copyWith(color: fg),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _priority(context),
                      style: AppText.caption.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
              check,
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: fg.withValues(alpha: featured ? 0.16 : 0.08),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  _due(context),
                  style: AppText.label.copyWith(color: fg),
                ),
              ),
              const Spacer(),
              delete,
            ],
          ),
        ],
      ),
    );
  }
}

/// A week of rings, each filled by the share of that day's tasks completed.
class _WeekRings extends StatelessWidget {
  final List<DateTime> week;
  final DateTime? selected;
  final List<Task> tasks;
  final ValueChanged<DateTime> onPick;

  const _WeekRings({
    required this.week,
    required this.selected,
    required this.tasks,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    return Row(children: [for (final day in week) Expanded(child: _cell(day))]);
  }

  Widget _cell(DateTime day) {
    final due = tasks
        .where((task) => task.dueTime != null && _sameDay(task.dueTime!, day))
        .toList();
    final done = due.where((task) => task.done).length;
    final focus = selected ?? DateTime.now();
    final active = _sameDay(day, focus);
    final size = active ? 48.0 : 38.0;

    return Semantics(
      button: true,
      selected: active,
      label:
          '${Fmt.weekdayName(day)} ${Fmt.monthDay(day)}, '
          '$done/${due.length}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onPick(day),
        child: Column(
          children: [
            Text(
              Fmt.weekdayName(day).substring(0, 3),
              style: AppText.label.copyWith(
                color: active ? AppColors.textPrimary : AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 50,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: CustomPaint(
                  painter: _RingPainter(
                    progress: due.isEmpty ? 0 : done / due.length,
                    track: AppColors.textPrimary.withValues(
                      alpha: due.isEmpty ? 0.12 : 0.26,
                    ),
                    color: AppColors.highlight.withValues(
                      alpha: active ? 1 : 0.6,
                    ),
                    width: active ? 5 : 4,
                  ),
                  child: SizedBox.square(
                    dimension: size,
                    child: Center(
                      child: Text(
                        '${day.day}',
                        style: AppText.label.copyWith(
                          fontSize: active ? 15 : 12.5,
                          color: active
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color track;
  final Color color;
  final double width;

  const _RingPainter({
    required this.progress,
    required this.track,
    required this.color,
    required this.width,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    final rect = (Offset.zero & size).deflate(width / 2);
    canvas.drawOval(rect, paint..color = track);
    if (progress > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress,
        false,
        paint..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress ||
      old.track != track ||
      old.color != color ||
      old.width != width;
}
