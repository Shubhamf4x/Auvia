import 'dart:io';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../core/fmt.dart';
import '../core/theme.dart';
import '../data/models.dart';

enum GlowPlacement { top, side }

class GlowBackground extends StatelessWidget {
  final GlowPlacement placement;
  final Palette? palette;
  const GlowBackground({
    super.key,
    this.placement = GlowPlacement.side,
    this.palette,
  });

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final shown = palette ?? AppColors.palette;
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _GlowPainter(
          bg: shown.bg,
          colors: shown.glow,
          placement: placement,
          strength: shown.isLight ? 1 : 0.5,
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
        glow(0.02, 0.10, 0.80, 0.34, colors[0], 0.42);
        glow(0.98, 0.04, 0.95, 0.38, colors[1], 0.60);
      case GlowPlacement.side:
        glow(1.05, 0.02, 0.90, 0.30, colors[1], 0.45);
        glow(-0.05, 0.98, 0.70, 0.26, colors[2], 0.35);
    }
  }

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.bg != bg ||
      old.colors != colors ||
      old.placement != placement ||
      old.strength != strength;
}

class GlowScaffold extends StatelessWidget {
  final Widget body;
  final Widget? bottomNavigationBar;
  final GlowPlacement placement;

  const GlowScaffold({
    super.key,
    required this.body,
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
          body: body,
          bottomNavigationBar: bottomNavigationBar,
        ),
      ],
    );
  }
}

double bottomInset(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom + 24;

class SoftSurface extends StatelessWidget {
  final Widget child;
  final double radius;
  final Color? color;
  final Color? edge;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const SoftSurface({
    super.key,
    required this.child,
    this.radius = AppRadius.card,
    this.color,
    this.edge,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      boxShadow: AppColors.shadow,
    ),
    child: Material(
      color: color ?? AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: edge ?? AppColors.hairline),
      ),
      child: InkWell(onTap: onTap, onLongPress: onLongPress, child: child),
    ),
  );
}

class TopBar extends StatelessWidget implements PreferredSizeWidget {
  final String? title;
  final Widget? trailing;

  const TopBar({super.key, this.title, this.trailing});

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
            onTap: () => Navigator.maybePop(context),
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
          trailing ?? const SizedBox(width: CircleButton.defaultSize),
        ],
      ),
    );
  }
}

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
    final button = SoftSurface(
      radius: size / 2,
      color: solid ? AppColors.pill : null,
      onTap: onTap,
      child: SizedBox.square(
        dimension: size,
        child: Icon(
          icon,
          size: size * 0.46,
          fill: filledIcon ? 1 : 0,
          color: color ?? (solid ? AppColors.onPill : AppColors.textPrimary),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

class IconDisc extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final double size;
  final String? imagePath;

  const IconDisc({
    super.key,
    required this.icon,
    this.color,
    this.size = 46,
    this.imagePath,
  });

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.accentSoft;
    final glyph = Icon(icon, size: size * 0.48, color: tint);
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.34),
        color: tint.withValues(alpha: AppColors.isLight ? 0.1 : 0.16),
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

class LayeredIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const LayeredIcon({
    super.key,
    required this.icon,
    required this.color,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    final plate = size * 0.8;
    final corners = BorderRadius.circular(size * 0.25);
    return SizedBox.square(
      dimension: size,
      child: Stack(
        children: [
          PositionedDirectional(
            top: 0,
            end: 0,
            child: Transform.rotate(
              angle: 0.2,
              child: Container(
                width: plate,
                height: plate,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.24),
                  borderRadius: corners,
                ),
              ),
            ),
          ),
          PositionedDirectional(
            bottom: 0,
            start: 0,
            child: Container(
              width: plate,
              height: plate,
              decoration: BoxDecoration(
                borderRadius: corners,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color.lerp(color, Colors.white, 0.34)!, color],
                ),
              ),
              child: Icon(icon, size: size * 0.46, color: Colors.white),
            ),
          ),
        ],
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
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const AppCard({
    super.key,
    required this.child,
    this.padding = AppPadding.card,
    this.color,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) => SoftSurface(
    color: color,
    onTap: onTap,
    onLongPress: onLongPress,
    child: Padding(padding: padding, child: child),
  );
}

class ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const ActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: onTap,
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayeredIcon(icon: icon, color: color),
        const SizedBox(height: 14),
        Text(
          label,
          style: AppText.label.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );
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
      child: SoftSurface(
        radius: 22,
        color: selected ? AppColors.pill : null,
        onTap: onTap,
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
    );
  }
}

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
  final Widget? leading;

  final bool solid;

  const PrimaryButton({
    super.key,
    required this.label,
    this.onTap,
    this.icon,
    this.leading,
    this.solid = true,
  });

  @override
  Widget build(BuildContext context) {
    final fg = solid ? AppColors.onPill : AppColors.textPrimary;
    return SoftSurface(
      radius: AppRadius.button,
      color: solid ? AppColors.pill : null,
      edge: solid ? null : AppColors.border,
      onTap: onTap,
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 10)],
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

  static Color color(ItemType t) => AppColors.isLight
      ? vivid(t)
      : switch (t) {
          ItemType.screenshot => const Color(0xFFC9A7FF),
          ItemType.document => const Color(0xFFF5A8D6),
          ItemType.note => const Color(0xFF7FE0C8),
          ItemType.receipt => const Color(0xFFF6B27A),
          ItemType.ticket => const Color(0xFF9CC2FF),
        };

  static Color vivid(ItemType t) => switch (t) {
    ItemType.screenshot => const Color(0xFF6D3BF5),
    ItemType.document => const Color(0xFFB4238F),
    ItemType.note => const Color(0xFF0F766E),
    ItemType.receipt => const Color(0xFFB45309),
    ItemType.ticket => const Color(0xFF2563EB),
  };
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
                color: AppColors.accentSoft,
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
