import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:ordo/app/theme.dart';

/// Makes [child] jump and throws a few dots around it each time [on] turns
/// true. Nothing moves the rest of the time.
class Burst extends StatefulWidget {
  const Burst({required this.on, required this.child, super.key});

  final bool on;
  final Widget child;

  @override
  State<Burst> createState() => _BurstState();
}

class _BurstState extends State<Burst> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
    value: 1,
  );

  @override
  void didUpdateWidget(Burst old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on && !MediaQuery.disableAnimationsOf(context)) {
      unawaited(_c.forward(from: 0));
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) => CustomPaint(
      foregroundPainter: _DotsPainter(_c.value, [
        OrdoColors.accent,
        OrdoColors.mint,
        OrdoColors.sky,
        OrdoColors.peach,
      ]),
      child: Transform.scale(
        scale: 1 + 0.14 * math.sin(math.pi * _c.value) * (1 - _c.value),
        child: child,
      ),
    ),
    child: widget.child,
  );
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter(this.progress, this.colors);

  static const _count = 12;

  final double progress;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final t = Curves.easeOutCubic.transform(progress);
    final center = size.center(Offset.zero);
    for (var i = 0; i < _count; i++) {
      final angle = 2 * math.pi * i / _count;
      final far = size.shortestSide * (0.42 + (i.isEven ? 0.42 : 0.28) * t);
      canvas.drawCircle(
        center + Offset(math.cos(angle), math.sin(angle)) * far,
        3.2 * (1 - progress) + 0.6,
        Paint()
          ..color = colors[i % colors.length].withValues(alpha: 1 - progress),
      );
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => old.progress != progress;
}
