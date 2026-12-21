import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:ordo/app/theme.dart';

/// Frosted panel: blur of what is behind, a faint light gradient and a thin
/// edge. Pressable when [onTap] is set (scales down slightly).
class GlassCard extends StatefulWidget {
  const GlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.onTap,
    this.radius = OrdoTheme.radius,
    this.tint,
    this.blur = true,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;

  /// Optional color washed over the glass (e.g. mint for a highlight).
  final Color? tint;

  /// Blur is the costly part; lists of many small cards can turn it off.
  final bool blur;

  @override
  State<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends State<GlassCard> {
  bool _pressed = false;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.radius);
    final tint = widget.tint;
    if (OrdoColors.isLight) return _interactive(_lightBody(radius, tint));
    Widget body = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            (tint ?? Colors.white).withValues(alpha: _hover ? 0.16 : 0.11),
            (tint ?? Colors.white).withValues(alpha: 0.03),
          ],
        ),
        border: Border.all(
          color: tint?.withValues(alpha: 0.45) ?? OrdoColors.glassBorder,
        ),
      ),
      child: Padding(padding: widget.padding, child: widget.child),
    );
    if (widget.blur) {
      body = BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: body,
      );
    }
    body = ClipRRect(borderRadius: radius, child: body);
    return _interactive(body);
  }

  /// Day look: solid white card with a soft shadow; a tint washes it lightly.
  Widget _lightBody(BorderRadius radius, Color? tint) => AnimatedContainer(
    duration: const Duration(milliseconds: 180),
    decoration: BoxDecoration(
      borderRadius: radius,
      color: tint == null
          ? OrdoColors.card
          : Color.alphaBlend(tint.withValues(alpha: 0.07), Colors.white),
      border: Border.all(
        color: tint?.withValues(alpha: 0.35) ?? OrdoColors.glassBorder,
      ),
      boxShadow: [
        BoxShadow(
          color: const Color(
            0xFF1B3A6B,
          ).withValues(alpha: _hover ? 0.12 : 0.06),
          blurRadius: _hover ? 28 : 18,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Padding(padding: widget.padding, child: widget.child),
  );

  Widget _interactive(Widget body) {
    final onTap = widget.onTap;
    if (onTap == null) return body;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: body,
        ),
      ),
    );
  }
}

/// Small rounded label, e.g. "🔥 3 días" or "+120 XP".
class GlassPill extends StatelessWidget {
  const GlassPill({required this.child, this.color, this.icon, super.key});

  final Widget child;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: c?.withValues(alpha: 0.16) ?? OrdoColors.glass,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: c?.withValues(alpha: 0.4) ?? OrdoColors.glassBorder,
        ),
      ),
      child: DefaultTextStyle.merge(
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: c),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: c ?? OrdoColors.textMuted),
              const SizedBox(width: 6),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

/// Rounded square holding an icon, used as list leading.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {this.color, super.key});

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? OrdoColors.indigoLight;
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Icon(icon, size: 20, color: color),
    );
  }
}

/// Title row of a card: small caps label with an optional trailing widget.
class CardHeader extends StatelessWidget {
  const CardHeader(this.title, {this.icon, this.trailing, super.key});

  final String title;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (icon != null) ...[
        Icon(icon, size: 18, color: OrdoColors.mint),
        const SizedBox(width: 8),
      ],
      Expanded(
        child: Text(
          title.toUpperCase(),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: OrdoColors.textMuted,
            letterSpacing: 1.4,
          ),
        ),
      ),
      ?trailing,
    ],
  );
}
