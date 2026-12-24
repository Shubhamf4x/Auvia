import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/scope.dart';
import '../../widgets/common.dart';
import '../../widgets/orb.dart';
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
            body: IndexedStack(
              index: _index,
              children: [
                HomeScreen(onProfile: () => setState(() => _index = 4)),
                const LibraryScreen(embedded: true),
                const AiChatScreen(embedded: true),
                const TasksScreen(embedded: true),
                const ProfileScreen(),
              ],
            ),
            bottomNavigationBar: _navBar(context),
          ),
        );
      },
    );
  }

  Widget _navBar(BuildContext context) {
    const fixedWidth = 32 + 10 + 62 + 12;
    final itemWidth = ((MediaQuery.sizeOf(context).width - fixedWidth) / 5)
        .clamp(36.0, 58.0);
    final bar = AppColors.isLight ? AppColors.surface : AppColors.surfaceAlt;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SoftSurface(
              radius: 31,
              color: bar,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _navItem(Symbols.home_rounded, 'home', 0, itemWidth),
                    _navItem(Symbols.folder_rounded, 'library', 1, itemWidth),
                    _navItem(null, 'ai', 2, itemWidth),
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
            CircleButton(
              icon: Symbols.document_scanner_rounded,
              size: 62,
              solid: true,
              tooltip: t(context, 'scan'),
              onTap: () => Navigator.pushNamed(context, '/scan'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navItem(IconData? icon, String key, int i, double width) {
    final active = _index == i;
    return Semantics(
      button: true,
      selected: active,
      child: Tooltip(
        message: t(context, key),
        child: InkResponse(
          radius: 30,
          onTap: () => setState(() => _index = i),
          child: SizedBox(
            width: width,
            height: 62,
            child: icon == null
                ? Center(
                    child: AnimatedScale(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutBack,
                      scale: active ? 1.12 : 1,
                      child: Orb(size: math.min(width, 42)),
                    ),
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        fill: active ? 1 : 0,
                        size: 25,
                        color: active
                            ? AppColors.accentSoft
                            : AppColors.textFaint,
                      ),
                      const SizedBox(height: 4),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOut,
                        width: active ? 14 : 0,
                        height: 3,
                        decoration: BoxDecoration(
                          color: AppColors.accentSoft,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
