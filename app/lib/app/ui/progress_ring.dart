import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:ordo/app/theme.dart';

/// The logo's motif: a thick ring that fills clockwise from the top and ends
/// in a mint dot. Animates to new values.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    required this.value,
    this.size = 140,
    this.stroke = 16,
    this.color,
    this.dotColor,
    this.child,
    super.key,
  });

  /// 0..1
  final double value;
  final double size;
  final double stroke;
  final Color? color;
  final Color? dotColor;
  final Widget? child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value.clamp(0, 1)),
    duration: const Duration(milliseconds: 1400),
    curve: Curves.easeOutCubic,
    builder: (_, v, child) => CustomPaint(
      painter: RingPainter(
        value: v,
        stroke: stroke,
        color: color ?? (OrdoColors.isLight ? OrdoColors.indigo : Colors.white),
        dotColor: dotColor ?? OrdoColors.mint,
      ),
      child: SizedBox.square(
        dimension: size,
        child: Center(child: child),
      ),
    ),
    child: child,
  );
}

class RingPainter extends CustomPainter {
  const RingPainter({
    required this.value,
    required this.stroke,
    required this.color,
    required this.dotColor,
    this.dotScale = 1,
  });

  final double value;
  final double stroke;
  final Color color;
  final Color dotColor;
  final double dotScale;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = (size.shortestSide - stroke) / 2;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = color.withValues(alpha: 0.18);
    canvas.drawCircle(center, r, track);

    final sweep = 2 * math.pi * value;
    if (sweep > 0.001) {
      final arc = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r),
        -math.pi / 2,
        sweep,
        false,
        arc,
      );
    }
    final end = -math.pi / 2 + sweep;
    final dot = center + Offset(math.cos(end), math.sin(end)) * r;
    final dotR = stroke * 0.7 * dotScale;
    canvas
      ..drawCircle(
        dot,
        dotR * 2.2,
        Paint()
          ..color = dotColor.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      )
      ..drawCircle(dot, dotR, Paint()..color = dotColor);
  }

  @override
  bool shouldRepaint(RingPainter old) =>
      old.value != value ||
      old.color != color ||
      old.dotColor != dotColor ||
      old.dotScale != dotScale;
}
