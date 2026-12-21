import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/app_state.dart';
import '../../data/scope.dart';
import '../../widgets/common.dart';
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
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  MediaQuery.paddingOf(context).top + 8,
                  20,
                  22,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Tooltip(
                          message: MaterialLocalizations.of(context)
                              .showMenuTooltip,
                          child: Semantics(
                            button: true,
                            child: GestureDetector(
                              onTap: () =>
                                  showMenuSheet(context, onProfile: onProfile),
                              child: const UserAvatar(size: 48),
                            ),
                          ),
                        ),
                        const Spacer(),
                        CircleButton(
                          icon: Symbols.search_rounded,
                          tooltip: t(context, 'search'),
                          onTap: () => Navigator.pushNamed(context, '/search'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Text(
                      t(context, _greetingKey()),
                      style: named
                          ? AppText.body.copyWith(
                              fontSize: 16,
                              color: AppColors.textPrimary,
                            )
                          : AppText.display,
                    ),
                    if (named)
                      Text(
                        state.userName,
                        style: AppText.display,
                        overflow: TextOverflow.ellipsis,
                      ),
                    const SizedBox(height: 20),
                    _AiCard(
                      onAsk: (q) => Navigator.pushNamed(
                        context,
                        '/ai-focus',
                        arguments: q,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverFillRemaining(
              hasScrollBody: false,
              child: Container(
                padding: EdgeInsets.fromLTRB(20, 2, 20, bottomInset(context)),
                decoration: BoxDecoration(
                  color: AppColors.bg.withValues(alpha: 0.92),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(36),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHeader(t(context, 'quickActions')),
                    Row(
                      children: [
                        _quickAction(
                          context,
                          Symbols.edit_note_rounded,
                          'note',
                          '/note-new',
                          solid: true,
                        ),
                        const SizedBox(width: 10),
                        _quickAction(
                          context,
                          Symbols.upload_file_rounded,
                          'upload',
                          '/upload',
                        ),
                        const SizedBox(width: 10),
                        _quickAction(
                          context,
                          Symbols.alarm_add_rounded,
                          'remindMe',
                          '/reminder-new',
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    AppCard(
                      onTap: () => Navigator.pushNamed(context, '/convert'),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const IconDisc(
                            icon: Symbols.swap_horiz_rounded,
                            size: 48,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t(context, 'convertT'),
                                  style: AppText.cardTitle,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  t(context, 'convertHint'),
                                  style: AppText.caption,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Symbols.chevron_right_rounded,
                            color: AppColors.textFaint,
                          ),
                        ],
                      ),
                    ),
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
                          child: ItemTile(
                            item: i,
                            onTap: () => openItem(context, i),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _quickAction(
    BuildContext context,
    IconData icon,
    String key,
    String route, {
    bool solid = false,
  }) {
    return Expanded(
      child: AppCard(
        onTap: () => Navigator.pushNamed(context, route),
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        child: Column(
          children: [
            IconDisc(icon: icon, solid: solid, size: 48),
            const SizedBox(height: 11),
            Text(
              t(context, key),
              style: AppText.label.copyWith(color: AppColors.textPrimary),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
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
    const radius = 34.0;
    final pillBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(26),
      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
    );
    return CustomPaint(
      foregroundPainter: GlassBorder(
        radius: radius,
        strength: 1.5,
        color: Colors.white,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          children: [
            const Positioned.fill(child: AuroraArt()),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Symbols.auto_awesome_rounded,
                          fill: 1,
                          size: 15,
                          color: Color(0xFF17141A),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            t(context, 'aiAssistant'),
                            style: AppText.label.copyWith(
                              color: const Color(0xFF17141A),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 92),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      t(context, 'askAnything'),
                      style: AppText.pageTitle.copyWith(
                        color: Colors.white,
                        fontSize: 26,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _ctrl,
                          cursorColor: Colors.white,
                          textInputAction: TextInputAction.send,
                          style: AppText.bodyStrong.copyWith(
                            color: Colors.white,
                          ),
                          decoration: InputDecoration(
                            fillColor: Colors.white.withValues(alpha: 0.14),
                            hintText: 'Find my train ticket',
                            hintStyle: AppText.body.copyWith(
                              color: Colors.white.withValues(alpha: 0.75),
                            ),
                            enabledBorder: pillBorder,
                            focusedBorder: pillBorder.copyWith(
                              borderSide: const BorderSide(
                                color: Colors.white70,
                              ),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 14,
                            ),
                          ),
                          onSubmitted: (_) => _ask(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: _ask,
                          child: const SizedBox.square(
                            dimension: 50,
                            child: Icon(
                              Symbols.arrow_upward_rounded,
                              color: Color(0xFF17141A),
                              size: 23,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
