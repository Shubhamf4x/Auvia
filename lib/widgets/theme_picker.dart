import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../data/scope.dart';
import 'common.dart';

class ThemeRow extends StatelessWidget {
  const ThemeRow({super.key});

  @override
  Widget build(BuildContext context) => StateRefresher(
    builder: (context, state) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 10,
        children: [
          for (final MapEntry(:key, value: palette) in palettes.entries)
            Tooltip(
              message: t(context, palette.label),
              child: _Choice(
                selected: state.themeKey == key,
                onTap: () => state.setTheme(key),
                child: SizedBox.square(
                  dimension: 36,
                  child: GlowBackground(
                    palette: palette,
                    placement: GlowPlacement.top,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class ThemeGrid extends StatelessWidget {
  const ThemeGrid({super.key});

  @override
  Widget build(BuildContext context) => StateRefresher(
    builder: (context, state) => LayoutBuilder(
      builder: (context, box) => Wrap(
        spacing: 12,
        runSpacing: 16,
        children: [
          for (final MapEntry(:key, value: palette) in palettes.entries)
            SizedBox(
              width: (box.maxWidth - 24) / 3,
              child: _Choice(
                selected: state.themeKey == key,
                onTap: () => state.setTheme(key),
                label: t(context, palette.label),
                child: SizedBox(
                  height: 124,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      GlowBackground(
                        palette: palette,
                        placement: GlowPlacement.top,
                      ),
                      _MiniScreen(palette),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Choice extends StatelessWidget {
  static const _radius = 22.0;

  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final String? label;

  const _Choice({
    required this.selected,
    required this.onTap,
    required this.child,
    this.label,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(_radius + 4),
              border: Border.all(
                color: selected ? AppColors.accentSoft : AppColors.border,
                width: 2,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(_radius),
                  child: child,
                ),
                if (selected)
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: AppColors.pill,
                    child: Icon(
                      Symbols.check_rounded,
                      size: 17,
                      color: AppColors.onPill,
                    ),
                  ),
              ],
            ),
          ),
          if (label case final label?) ...[
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: AppText.label.copyWith(
                color: selected
                    ? AppColors.textPrimary
                    : AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class _MiniScreen extends StatelessWidget {
  final Palette palette;
  const _MiniScreen(this.palette);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(11, 14, 11, 11),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        _bar(38, 6, [palette.textPrimary, palette.textPrimary]),
        _bar(24, 5, [palette.textSecondary, palette.textSecondary]),
        const Spacer(),
        _bar(double.infinity, 24, palette.aiGrad),
        _bar(double.infinity, 16, [palette.surfaceHigh, palette.surfaceAlt]),
      ],
    ),
  );

  Widget _bar(double width, double height, List<Color> colors) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      gradient: LinearGradient(colors: colors),
      borderRadius: BorderRadius.circular(height / 2.4),
    ),
  );
}
