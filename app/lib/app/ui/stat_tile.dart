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
    super.key,
  });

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
  Widget build(BuildContext context) {
    final muted = Theme.of(context).textTheme.bodySmall;
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 16, color: color),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label.toUpperCase(),
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: OrdoColors.textMuted,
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
                      style: sora(24, FontWeight.w700).copyWith(
                        color: valueColor ?? OrdoColors.text,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (captionIcon != null) ...[
                      Icon(captionIcon, size: 13, color: captionColor),
                      const SizedBox(width: 2),
                    ],
                    Flexible(
                      child: Text(
                        caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: captionColor == null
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
        ],
      ),
    );
  }
}
