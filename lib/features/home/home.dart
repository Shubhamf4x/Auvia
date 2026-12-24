import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/scope.dart';
import '../../widgets/common.dart';
import '../../widgets/orb.dart';
import '../../widgets/user_avatar.dart';
import '../library/item_detail.dart';
import 'menu_sheet.dart';

class HomeScreen extends StatelessWidget {
  final VoidCallback onProfile;
  const HomeScreen({super.key, required this.onProfile});

  String _greetingKey() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'greetingMorning';
    if (hour < 17) return 'greetingAfternoon';
    return 'greetingEvening';
  }

  @override
  Widget build(BuildContext context) {
    return StateRefresher(
      builder: (context, state) {
        final recent = state.recentItems.take(3).toList();
        final named =
            state.userName.isNotEmpty && state.userName != AppState.guestName;
        return ListView(
          padding: EdgeInsets.fromLTRB(
            20,
            MediaQuery.paddingOf(context).top + 12,
            20,
            bottomInset(context),
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (named) ...[
                        Text(t(context, _greetingKey()), style: AppText.body),
                        Text(
                          state.userName,
                          style: AppText.pageTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ] else
                        Text(
                          t(context, _greetingKey()),
                          style: AppText.pageTitle,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                CircleButton(
                  icon: Symbols.search_rounded,
                  tooltip: t(context, 'search'),
                  onTap: () => Navigator.pushNamed(context, '/search'),
                ),
                const SizedBox(width: 10),
                Tooltip(
                  message: MaterialLocalizations.of(context).showMenuTooltip,
                  child: Semantics(
                    button: true,
                    child: GestureDetector(
                      onTap: () => showMenuSheet(context, onProfile: onProfile),
                      child: const UserAvatar(size: 48),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            _AiCard(
              onAsk: (q) =>
                  Navigator.pushNamed(context, '/ai-focus', arguments: q),
            ),
            SectionHeader(t(context, 'quickActions')),
            for (final (index, pair) in const [
              [
                (Symbols.edit_note_rounded, 'note', '/note-new', ItemType.note),
                (
                  Symbols.payments_rounded,
                  'spendingT',
                  '/spending',
                  ItemType.screenshot,
                ),
              ],
              [
                (
                  Symbols.alarm_add_rounded,
                  'remindMe',
                  '/reminder-new',
                  ItemType.receipt,
                ),
                (
                  Symbols.swap_horiz_rounded,
                  'convertT',
                  '/convert',
                  ItemType.ticket,
                ),
              ],
            ].indexed) ...[
              if (index > 0) const SizedBox(height: 12),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    for (final (icon, label, route, type) in pair)
                      Expanded(
                        child: ActionTile(
                          icon: icon,
                          label: t(context, label),
                          color: ItemTypeBadge.vivid(type),
                          onTap: () => Navigator.pushNamed(context, route),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            SectionHeader(
              t(context, 'recentActivity'),
              action: t(context, 'seeAll'),
              onAction: () => Navigator.pushNamed(context, '/recent'),
            ),
            if (recent.isEmpty)
              EmptyState(
                icon: Symbols.auto_awesome_rounded,
                title: t(context, 'noActivityYet'),
                message: t(context, 'noActivityHint'),
              )
            else
              ...recent.map(
                (i) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ItemTile(item: i, onTap: () => openItem(context, i)),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _AiCard extends StatefulWidget {
  final void Function(String) onAsk;
  const _AiCard({required this.onAsk});

  @override
  State<_AiCard> createState() => _AiCardState();
}

class _AiCardState extends State<_AiCard> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _ask() {
    final question = _ctrl.text.trim();
    _ctrl.clear();
    widget.onAsk(question);
  }

  @override
  Widget build(BuildContext context) {
    final edge = OutlineInputBorder(
      borderRadius: BorderRadius.circular(26),
      borderSide: BorderSide.none,
    );
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Row(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(6, 8, 6, 0),
                child: Orb(size: 112, grounded: true),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.accentDim,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        t(context, 'aiAssistant'),
                        style: AppText.label.copyWith(
                          fontSize: 12,
                          color: AppColors.accentSoft,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      t(context, 'askAnything'),
                      style: AppText.pageTitle.copyWith(fontSize: 19),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _ctrl,
            textInputAction: TextInputAction.send,
            style: AppText.bodyStrong,
            decoration: InputDecoration(
              fillColor: AppColors.surfaceAlt,
              hintText: 'Find my train ticket',
              enabledBorder: edge,
              focusedBorder: edge.copyWith(
                borderSide: BorderSide(color: AppColors.accent, width: 1.4),
              ),
              contentPadding: const EdgeInsetsDirectional.fromSTEB(
                20,
                16,
                8,
                16,
              ),
              suffixIcon: Padding(
                padding: const EdgeInsets.all(6),
                child: IconButton.filled(
                  tooltip: t(context, 'askAI'),
                  onPressed: _ask,
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.pill,
                    foregroundColor: AppColors.onPill,
                    fixedSize: const Size.square(42),
                  ),
                  icon: const Icon(Symbols.arrow_upward_rounded, size: 22),
                ),
              ),
            ),
            onSubmitted: (_) => _ask(),
          ),
        ],
      ),
    );
  }
}
