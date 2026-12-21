import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../core/fmt.dart';
import '../core/theme.dart';
import '../data/models.dart';

/// Where the colour glow sits behind a screen.
enum GlowPlacement { top, side }

class GlowBackground extends StatelessWidget {
  final GlowPlacement placement;
  const GlowBackground({super.key, this.placement = GlowPlacement.side});

  @override
  Widget build(BuildContext context) {
    Theme.of(context); // Repaint when the theme changes.
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _GlowPainter(
          bg: AppColors.bg,
          colors: AppColors.glow,
          placement: placement,
          strength: AppColors.isLight ? 0.45 : 1,
        ),
      ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  final Color bg;
  final List<Color> colors;
  final GlowPlacement placement;
  final double strength;

  const _GlowPainter({
    required this.bg,
    required this.colors,
    required this.placement,
    required this.strength,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    final w = size.width, h = size.height;
    if (w == 0 || h == 0) return;

    void glow(double x, double y, double rx, double ry, Color c, double a) {
      final r = rx * w;
      final alpha = a * strength;
      canvas.save();
      canvas.translate(x * w, y * h);
      canvas.scale(1, (ry * h) / r);
      canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              c.withValues(alpha: alpha),
              c.withValues(alpha: alpha * 0.72),
              c.withValues(alpha: alpha * 0.28),
              c.withValues(alpha: 0),
            ],
            stops: const [0, 0.35, 0.7, 1],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: r)),
      );
      canvas.restore();
    }

    switch (placement) {
      case GlowPlacement.top:
        glow(0.15, 0.06, 1.0, 0.42, colors[0], 0.72);
        glow(0.95, 0.20, 0.85, 0.40, colors[1], 0.75);
        glow(0.50, 0.02, 0.32, 0.26, bg, 0.55);
      case GlowPlacement.side:
        glow(1.05, 0.12, 0.62, 0.22, colors[2], 0.55);
        glow(1.10, 0.42, 0.95, 0.34, colors[1], 0.72);
        glow(1.12, 0.36, 0.55, 0.20, colors[0], 0.45);
        glow(1.08, 0.80, 0.55, 0.26, colors[2], 0.32);
    }
  }

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.bg != bg ||
      old.colors != colors ||
      old.placement != placement ||
      old.strength != strength;
}

/// A scaffold with the glow painted behind its content.
class GlowScaffold extends StatelessWidget {
  final Widget body;
  final Widget? drawer;
  final Widget? bottomNavigationBar;
  final GlowPlacement placement;

  const GlowScaffold({
    super.key,
    required this.body,
    this.drawer,
    this.bottomNavigationBar,
    this.placement = GlowPlacement.side,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: GlowBackground(placement: placement)),
        Scaffold(
          backgroundColor: Colors.transparent,
          extendBody: true,
          drawer: drawer,
          body: body,
          bottomNavigationBar: bottomNavigationBar,
        ),
      ],
    );
  }
}

/// Space a scrolling page must leave at the bottom, clear of the floating
/// navigation bar and the system gesture area.
double bottomInset(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom + 24;

/// Hairline that is brighter at two corners and fades along the edges.
class GlassBorder extends CustomPainter {
  final double radius;
  final double strength;
  final Color color;

  GlassBorder({required this.radius, this.strength = 1, Color? color})
    : color = color ?? (AppColors.isLight ? AppColors.textFaint : Colors.white);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(0.5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: 0.12 * strength),
            color.withValues(alpha: 0.30 * strength),
            color.withValues(alpha: 0.08 * strength),
            color.withValues(alpha: 0.34 * strength),
          ],
          stops: const [0, 0.3, 0.65, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(GlassBorder old) =>
      old.radius != radius || old.strength != strength || old.color != color;
}

class TopBar extends StatelessWidget implements PreferredSizeWidget {
  final String? title;
  final VoidCallback? onMenu;
  final VoidCallback? onProfile;
  final bool showProfile;
  final Widget? trailing;

  const TopBar({
    super.key,
    this.title,
    this.onMenu,
    this.onProfile,
    this.showProfile = true,
    this.trailing,
  });

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 60,
      child: Row(
        children: [
          CircleButton(
            icon: Symbols.arrow_back_rounded,
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onTap: onMenu ?? () => Navigator.maybePop(context),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                title ?? '',
                textAlign: TextAlign.center,
                style: AppText.sectionHeading,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          trailing ??
              (showProfile
                  ? CircleButton(
                      icon: Symbols.person_rounded,
                      onTap:
                          onProfile ??
                          () => Navigator.pushNamed(context, '/profile'),
                    )
                  : const SizedBox(width: CircleButton.defaultSize)),
        ],
      ),
    );
  }
}

/// Round glass button.
class CircleButton extends StatelessWidget {
  static const defaultSize = 48.0;

  final IconData icon;
  final VoidCallback? onTap;
  final Color? color;
  final double size;
  final bool solid;
  final bool filledIcon;
  final String? tooltip;

  const CircleButton({
    super.key,
    required this.icon,
    this.onTap,
    this.color,
    this.size = defaultSize,
    this.solid = false,
    this.filledIcon = false,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: solid ? AppColors.pill : AppColors.card,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: CustomPaint(
          foregroundPainter: solid ? null : GlassBorder(radius: size / 2),
          child: SizedBox.square(
            dimension: size,
            child: Icon(
              icon,
              size: size * 0.46,
              fill: filledIcon ? 1 : 0,
              color:
                  color ?? (solid ? AppColors.onPill : AppColors.textPrimary),
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// Icon on a disc: solid for emphasis, tinted glass otherwise.
class IconDisc extends StatelessWidget {
  final IconData icon;
  final bool solid;
  final Color? color;
  final double size;
  final String? imagePath;

  const IconDisc({
    super.key,
    required this.icon,
    this.solid = false,
    this.color,
    this.size = 46,
    this.imagePath,
  });

  @override
  Widget build(BuildContext context) {
    final glyph = Icon(
      icon,
      size: size * 0.46,
      color: solid ? AppColors.onPill : color ?? AppColors.textPrimary,
    );
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: solid
            ? AppColors.pill
            : AppColors.textPrimary.withValues(alpha: 0.09),
      ),
      child: imagePath == null
          ? glyph
          : Image.file(
              File(imagePath!),
              cacheWidth: 160,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => glyph,
            ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final int? count;

  const SectionHeader(
    this.title, {
    super.key,
    this.action,
    this.onAction,
    this.count,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 26, bottom: 14, left: 4, right: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: CountedLabel(title, count, AppText.sectionHeading)),
          if (action != null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onAction,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(action!, style: AppText.label),
                  Icon(
                    Symbols.chevron_right_rounded,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Text with a small raised count beside it.
class CountedLabel extends StatelessWidget {
  final String text;
  final int? count;
  final TextStyle style;
  const CountedLabel(this.text, this.count, this.style, {super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: Text(text, style: style, overflow: TextOverflow.ellipsis),
        ),
        if (count != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 3),
            child: Text(
              '$count',
              style: style.copyWith(fontSize: style.fontSize! * 0.68),
            ),
          ),
      ],
    );
  }
}

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final bool featured;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const AppCard({
    super.key,
    required this.child,
    this.padding = AppPadding.card,
    this.color,
    this.featured = false,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Ink(
          decoration: BoxDecoration(
            // A translucent colour would also dim the gradient.
            color: featured ? null : color ?? AppColors.card,
            gradient: featured ? AppColors.aiGradient : null,
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child: CustomPaint(
            foregroundPainter: GlassBorder(
              radius: AppRadius.card,
              strength: featured ? 1.4 : 1,
              color: featured ? Colors.white : null,
            ),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            IconDisc(icon: icon, size: 56),
            const SizedBox(height: 16),
            Text(title, style: AppText.cardTitle, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(message!, style: AppText.body, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pill used for choices and suggestions.
class PillChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;

  const PillChip({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.onPill : AppColors.textPrimary;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.pill : AppColors.card,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: CustomPaint(
            foregroundPainter: selected ? null : GlassBorder(radius: 22),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 17, color: fg),
                    const SizedBox(width: 7),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.label.copyWith(color: fg),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Row that opens something: search bars, pickers and settings.
class GlassRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool muted;
  final bool disc;

  const GlassRow({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.trailing,
    this.muted = false,
    this.disc = false,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: disc
          ? const EdgeInsets.fromLTRB(10, 10, 16, 10)
          : const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Row(
        children: [
          if (disc)
            IconDisc(icon: icon, size: 42)
          else
            Icon(icon, size: 21, color: AppColors.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: muted
                  ? AppText.body
                  : disc
                  ? AppText.cardTitle
                  : AppText.bodyStrong,
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;

  /// Solid pill when true, outlined glass when false.
  final bool solid;

  const PrimaryButton({
    super.key,
    required this.label,
    this.onTap,
    this.icon,
    this.solid = true,
  });

  @override
  Widget build(BuildContext context) {
    final fg = solid ? AppColors.onPill : AppColors.textPrimary;
    return Material(
      color: solid ? AppColors.pill : AppColors.card,
      borderRadius: BorderRadius.circular(AppRadius.button),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: CustomPaint(
          foregroundPainter: solid
              ? null
              : GlassBorder(radius: AppRadius.button),
          child: Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: fg),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.button.copyWith(color: fg),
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

/// Soft abstract petals used on hero surfaces.
class AuroraArt extends StatelessWidget {
  const AuroraArt({super.key});

  @override
  Widget build(BuildContext context) {
    Theme.of(context); // Repaint when the theme changes.
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _ArtPainter(AppColors.glow, AppColors.aiGradStart),
      ),
    );
  }
}

class _ArtPainter extends CustomPainter {
  final List<Color> glow;
  final Color deep;
  const _ArtPainter(this.glow, this.deep);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final w = size.width, h = size.height;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(glow[0], deep, 0.12)!,
            glow[1],
            Color.lerp(deep, Colors.black, 0.12)!,
          ],
          stops: const [0, 0.5, 1],
        ).createShader(rect),
    );

    canvas.save();
    canvas.clipRect(rect);
    for (var i = 0; i < 7; i++) {
      final angle = -math.pi * (0.08 + i * 0.14);
      final len = h * (0.62 - (i - 3).abs() * 0.05);
      final petal = Rect.fromLTWH(-len * 0.17, -len, len * 0.34, len);
      canvas.save();
      canvas.translate(w * 0.68, h * 0.62);
      canvas.rotate(angle + math.pi / 2);
      canvas.drawOval(
        petal,
        Paint()
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3.0 + i % 3 * 2)
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              (i.isEven ? glow[0] : glow[2]).withValues(alpha: 0.62),
              deep.withValues(alpha: 0.75),
            ],
          ).createShader(petal),
      );
      canvas.restore();
    }
    canvas.restore();

    // Keeps text at the bottom readable.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            deep.withValues(alpha: 0),
            Color.lerp(deep, Colors.black, 0.25)!.withValues(alpha: 0.78),
          ],
          stops: const [0.3, 0.72],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.glow != glow || old.deep != deep;
}

/// Disc of art with a glyph, for hero moments on inner screens.
class HeroOrb extends StatelessWidget {
  final IconData icon;
  final double size;
  const HeroOrb({super.key, required this.icon, this.size = 116});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: GlassBorder(
        radius: size / 2,
        strength: 1.6,
        color: Colors.white,
      ),
      child: ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const AuroraArt(),
              Icon(icon, color: Colors.white, size: size * 0.36),
            ],
          ),
        ),
      ),
    );
  }
}

class ItemTypeBadge {
  static IconData icon(ItemType t) {
    switch (t) {
      case ItemType.screenshot:
        return Symbols.crop_free_rounded;
      case ItemType.document:
        return Symbols.description_rounded;
      case ItemType.note:
        return Symbols.sticky_note_2_rounded;
      case ItemType.receipt:
        return Symbols.receipt_long_rounded;
      case ItemType.ticket:
        return Symbols.local_activity_rounded;
    }
  }

  static Color color(ItemType t) {
    if (AppColors.isLight) return AppColors.accentDeep;
    switch (t) {
      case ItemType.screenshot:
        return const Color(0xFFC9A7FF);
      case ItemType.document:
        return const Color(0xFFF5A8D6);
      case ItemType.note:
        return const Color(0xFFEFF274);
      case ItemType.receipt:
        return const Color(0xFFF6B27A);
      case ItemType.ticket:
        return const Color(0xFFFF9D96);
    }
  }
}

class ItemTile extends StatelessWidget {
  final LifeItem item;
  final VoidCallback? onTap;

  const ItemTile({super.key, required this.item, this.onTap});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      onTap: onTap,
      child: Row(
        children: [
          IconDisc(
            icon: ItemTypeBadge.icon(item.type),
            color: ItemTypeBadge.color(item.type),
            imagePath: item.imagePath,
            size: 48,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: AppText.cardTitle,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.type.label} · ${Fmt.relative(item.createdAt)}',
                  style: AppText.caption,
                ),
              ],
            ),
          ),
          if (item.important)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Icon(
                Symbols.bookmark_rounded,
                fill: 1,
                size: 18,
                color: AppColors.highlight,
              ),
            ),
          const SizedBox(width: 6),
          Icon(
            Symbols.chevron_right_rounded,
            color: AppColors.textSecondary,
            size: 22,
          ),
        ],
      ),
    );
  }
}
