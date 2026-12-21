import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/scope.dart';
import '../../widgets/common.dart';
import '../../widgets/theme_picker.dart';
import '../../widgets/user_avatar.dart';

Future<void> showMenuSheet(
  BuildContext context, {
  required VoidCallback onProfile,
}) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _MenuSheet(onProfile: onProfile),
);

class _MenuSheet extends StatelessWidget {
  final VoidCallback onProfile;
  const _MenuSheet({required this.onProfile});

  @override
  Widget build(BuildContext context) => StateRefresher(
    builder: (context, state) => SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        18,
        12,
        18,
        MediaQuery.paddingOf(context).bottom + 22,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 42,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.textFaint.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: const EdgeInsets.all(12),
            onTap: () {
              Navigator.pop(context);
              onProfile();
            },
            child: Row(
              children: [
                const UserAvatar(size: 54),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.userName,
                        style: AppText.sectionHeading,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        state.account?.email ?? t(context, 'profile'),
                        style: AppText.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Icon(Symbols.chevron_right_rounded, color: AppColors.textFaint),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _tiles([
            _Tile(
              Symbols.sticky_note_2_rounded,
              'notesL',
              '/notes-page',
              count: state.countType(ItemType.note),
            ),
            _Tile(
              Symbols.alarm_rounded,
              'remindersT',
              '/reminders-page',
              count: state.upcomingReminders.length,
            ),
            const _Tile(Symbols.add_task_rounded, 'newTask', '/task-new'),
          ]),
          const SizedBox(height: 10),
          _tiles(const [
            _Tile(Symbols.upload_file_rounded, 'upload', '/upload'),
            _Tile(Symbols.swap_horiz_rounded, 'convertT', '/convert'),
            _Tile(Symbols.history_rounded, 'recentActivity', '/recent'),
          ]),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(t(context, 'appearance'), style: AppText.label),
          ),
          const SizedBox(height: 10),
          const ThemeRow(),
        ],
      ),
    ),
  );

  Widget _tiles(List<_Tile> tiles) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [for (final tile in tiles) Expanded(child: tile)],
    ),
  );
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String route;
  final int count;
  const _Tile(this.icon, this.label, this.route, {this.count = 0});

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.fromLTRB(8, 15, 8, 13),
    onTap: () {
      Navigator.pop(context);
      Navigator.pushNamed(context, route);
    },
    child: Column(
      children: [
        Badge.count(
          count: count,
          isLabelVisible: count > 0,
          backgroundColor: AppColors.pill,
          textColor: AppColors.onPill,
          child: IconDisc(icon: icon, color: AppColors.accentSoft),
        ),
        const SizedBox(height: 9),
        Text(
          t(context, label),
          style: AppText.label.copyWith(color: AppColors.textPrimary),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );
}
