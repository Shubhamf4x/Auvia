import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/scope.dart';
import '../../widgets/common.dart';
import '../ai/ai_chat.dart';
import '../home/home.dart';
import '../library/library.dart';
import '../profile/profile.dart';
import '../tasks/tasks.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return StateRefresher(
      builder: (context, state) {
        return PopScope(
          canPop: _index == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) setState(() => _index = 0);
          },
          child: GlowScaffold(
            placement: _index == 0 ? GlowPlacement.top : GlowPlacement.side,
            drawer: _buildDrawer(context),
            body: IndexedStack(
              index: _index,
              children: const [
                HomeScreen(),
                LibraryScreen(embedded: true),
                AiChatScreen(embedded: true),
                TasksScreen(embedded: true),
                ProfileScreen(),
              ],
            ),
            bottomNavigationBar: _navBar(context),
          ),
        );
      },
    );
  }

  Widget _navBar(BuildContext context) {
    const fixedWidth = 32 + 10 + 62 + 10 + 10;
    final itemWidth = ((MediaQuery.sizeOf(context).width - fixedWidth) / 5)
        .clamp(36.0, 54.0);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Frosted(
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _navItem(Symbols.home_rounded, 'home', 0, itemWidth),
                    _navItem(Symbols.folder_rounded, 'library', 1, itemWidth),
                    _navItem(Symbols.auto_awesome_rounded, 'ai', 2, itemWidth),
                    _navItem(
                      Symbols.check_circle_rounded,
                      'tasks',
                      3,
                      itemWidth,
                    ),
                    _navItem(Symbols.person_rounded, 'profile', 4, itemWidth),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            _Frosted(
              child: Tooltip(
                message: t(context, 'scan'),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.pushNamed(context, '/scan'),
                  child: SizedBox.square(
                    dimension: 62,
                    child: Icon(
                      Symbols.document_scanner_rounded,
                      color: AppColors.textPrimary,
                      size: 25,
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

  Widget _navItem(IconData icon, String key, int i, double width) {
    final active = _index == i;
    return Semantics(
      button: true,
      selected: active,
      child: Tooltip(
        message: t(context, key),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => setState(() => _index = i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            width: active ? width + 10 : width,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.textPrimary.withValues(alpha: active ? 0.16 : 0),
              borderRadius: BorderRadius.circular(26),
            ),
            child: Icon(
              icon,
              fill: active ? 1 : 0,
              size: 25,
              color: active ? AppColors.textPrimary : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDrawer(BuildContext context) {
    final state = AppScope.of(context);
    Widget item(IconData icon, String key, String route) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassRow(
        disc: true,
        icon: icon,
        label: t(context, key),
        onTap: () {
          Navigator.pop(context);
          Navigator.pushNamed(context, route);
        },
      ),
    );

    return Drawer(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadiusDirectional.horizontal(
          end: Radius.circular(36),
        ),
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 24),
              child: Row(
                children: [
                  const HeroOrb(icon: Symbols.auto_awesome_rounded, size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      state.userName,
                      style: AppText.pageTitle.copyWith(fontSize: 22),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            item(Symbols.sticky_note_2_rounded, 'notesL', '/notes-page'),
            item(Symbols.upload_file_rounded, 'upload', '/upload'),
            item(Symbols.swap_horiz_rounded, 'convertT', '/convert'),
            item(Symbols.alarm_rounded, 'remindersT', '/reminders-page'),
          ],
        ),
      ),
    );
  }
}

class _Frosted extends StatelessWidget {
  final Widget child;
  const _Frosted({required this.child});

  @override
  Widget build(BuildContext context) {
    const radius = 31.0;
    return CustomPaint(
      foregroundPainter: GlassBorder(radius: radius, strength: 1.3),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Material(
            color: Color.alphaBlend(
              AppColors.card,
              AppColors.bg.withValues(alpha: 0.55),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
