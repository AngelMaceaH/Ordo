import 'package:flutter/material.dart';
import 'package:ordo/app/theme.dart';

/// Flat card: one surface color, no border or shadow. With [onTap] it is a
/// button, with the theme's hover, focus and pressed states.
class GlassCard extends StatelessWidget {
  const GlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.onTap,
    this.tint,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  /// Optional color washed over the card (a warning, something achieved).
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final tint = this.tint;
    final radius = BorderRadius.circular(OrdoRadius.lg);
    return Material(
      color: tint == null
          ? OrdoColors.card
          : Color.alphaBlend(tint.withValues(alpha: 0.1), OrdoColors.card),
      borderRadius: radius,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
    );
  }
}

/// Small rounded label, e.g. "3 días" or "+120 XP".
class GlassPill extends StatelessWidget {
  const GlassPill({required this.child, this.color, this.icon, super.key});

  final Widget child;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c?.withValues(alpha: 0.12) ?? OrdoColors.glass,
        borderRadius: BorderRadius.circular(OrdoRadius.full),
      ),
      child: DefaultTextStyle.merge(
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: c,
          fontWeight: FontWeight.w600,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: c ?? OrdoColors.textMuted),
              const SizedBox(width: 6),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

/// Soft circle holding an icon, used as list leading.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {this.color, super.key});

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    height: 38,
    decoration: BoxDecoration(color: OrdoColors.glass, shape: BoxShape.circle),
    child: Icon(icon, size: 18, color: color ?? OrdoColors.accent),
  );
}

/// Title row of a card or a section, with an optional trailing widget.
class CardHeader extends StatelessWidget {
  const CardHeader(this.title, {this.trailing, super.key});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
      ),
      ?trailing,
    ],
  );
}

/// Rows separated by a thin line, without a box around them.
class RowGroup extends StatelessWidget {
  const RowGroup({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, c) in children.indexed) ...[
        if (i > 0) const Divider(),
        c,
      ],
    ],
  );
}

/// What ends a row, such as an amount: it shrinks before it leaves the name
/// without room on a phone.
class RowEnd extends StatelessWidget {
  const RowEnd({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxWidth: MediaQuery.sizeOf(context).width * 0.35,
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: child,
    ),
  );
}

/// A row of a list: optional icon, title, one line of detail and what goes
/// at the end.
class ListRow extends StatelessWidget {
  const ListRow({
    required this.title,
    this.subtitle,
    this.subtitleColor,
    this.leading,
    this.trailing,
    this.onTap,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Color? subtitleColor;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.titleSmall,
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: theme.bodySmall?.copyWith(color: subtitleColor),
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 12),
            RowEnd(child: trailing!),
          ],
        ],
      ),
    );
    return onTap == null
        ? row
        : InkWell(
            borderRadius: BorderRadius.circular(OrdoRadius.sm),
            onTap: onTap,
            child: row,
          );
  }
}
