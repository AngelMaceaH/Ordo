import 'package:flutter/material.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';

/// A headline number with an icon, label and caption, on glass.
class StatTile extends StatelessWidget {
  const StatTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.caption,
    this.valueColor,
    this.captionColor,
    this.trailing,
    this.captionIcon,
    this.highlight = false,
    this.onOpen,
    super.key,
  });

  /// Filled deep card with light text, for the lead KPI of a row.
  final bool highlight;

  /// Shows a round ↗ button that opens the detail.
  final VoidCallback? onOpen;

  final IconData? captionIcon;

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String caption;
  final Color? valueColor;
  final Color? captionColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    // Half-width tiles on phones: smaller number, two-line texts, and the
    // whole card opens the detail instead of the ↗ button.
    builder: (context, c) => _build(context, compact: c.maxWidth < 240),
  );

  Widget _build(BuildContext context, {required bool compact}) {
    final hl = highlight;
    final fg = hl ? Colors.white : OrdoColors.text;
    final soft = hl ? Colors.white70 : OrdoColors.textMuted;
    final base = Theme.of(context).textTheme.bodySmall;
    final muted = hl ? base?.copyWith(color: soft) : base;
    final body = Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 16, color: hl ? Colors.white : color),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label.toUpperCase(),
                      maxLines: compact ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: soft,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (_, t, child) => Opacity(
                    opacity: t,
                    child: Transform.translate(
                      offset: Offset(0, 6 * (1 - t)),
                      child: child,
                    ),
                  ),
                  child: Text(
                    value,
                    style: sora(compact ? 20 : 24, FontWeight.w700).copyWith(
                      color: hl ? fg : (valueColor ?? fg),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  if (captionIcon != null) ...[
                    Icon(
                      captionIcon,
                      size: 13,
                      color: hl ? fg : captionColor,
                    ),
                    const SizedBox(width: 2),
                  ],
                  Flexible(
                    child: Text(
                      caption,
                      maxLines: compact ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: captionColor == null || hl
                          ? muted
                          : muted?.copyWith(
                              color: captionColor,
                              fontWeight: FontWeight.w600,
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        // No room for the ring on narrow tiles.
        if (trailing != null && MediaQuery.sizeOf(context).width >= 480) ...[
          const SizedBox(width: 12),
          trailing!,
        ],
        if (onOpen != null && !compact) ...[
          const SizedBox(width: 10),
          Align(
            alignment: Alignment.topCenter,
            child: _OpenButton(onTap: onOpen!, light: hl),
          ),
        ],
      ],
    );
    if (!hl) {
      return GlassCard(
        padding: EdgeInsets.all(compact ? 14 : 18),
        onTap: onOpen,
        child: body,
      );
    }
    final p = OrdoColors.palette;
    return GestureDetector(
      onTap: onOpen,
      child: Container(
        padding: EdgeInsets.all(compact ? 14 : 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(OrdoTheme.radius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [p.heroStart, p.heroEnd],
          ),
          boxShadow: [
            BoxShadow(
              color: p.heroEnd.withValues(alpha: 0.35),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: body,
      ),
    );
  }
}

/// Round outlined ↗ button, as on the reference dashboards.
class _OpenButton extends StatelessWidget {
  const _OpenButton({required this.onTap, required this.light});

  final VoidCallback onTap;
  final bool light;

  @override
  Widget build(BuildContext context) => Material(
    color: light ? Colors.white : Colors.transparent,
    shape: CircleBorder(
      side: BorderSide(
        color: light ? Colors.white : OrdoColors.text.withValues(alpha: 0.7),
        width: 1.4,
      ),
    ),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: SizedBox(
        width: 34,
        height: 34,
        child: Icon(
          Icons.north_east,
          size: 16,
          color: light ? OrdoColors.palette.heroEnd : OrdoColors.text,
        ),
      ),
    ),
  );
}

/// KPI tiles in a grid: up to [maxPerRow] per row on wide screens, two on
/// phones. With an odd count on two columns, the first tile takes the whole
/// row.
class KpiGrid extends StatelessWidget {
  const KpiGrid({required this.tiles, this.maxPerRow = 4, super.key});

  final List<Widget> tiles;
  final int maxPerRow;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final fit = c.maxWidth >= 1000 ? 4 : (c.maxWidth >= 700 ? 3 : 2);
      final perRow = fit < maxPerRow ? fit : maxPerRow;
      final gap = c.maxWidth < 600 ? 12.0 : 16.0;
      final width = (c.maxWidth - gap * (perRow - 1)) / perRow;
      final fullFirst = perRow == 2 && tiles.length.isOdd;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (i, t) in tiles.indexed)
            SizedBox(
              width: i == 0 && fullFirst ? c.maxWidth : width,
              child: t,
            ),
        ],
      );
    },
  );
}
