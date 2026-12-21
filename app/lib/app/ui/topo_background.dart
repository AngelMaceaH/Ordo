import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:ordo/app/theme.dart';

/// Light mode backdrop: a soft blue-gray wash with thin contour lines, like a
/// topographic map. Static, so it costs one paint.
class TopoBackground extends StatelessWidget {
  const TopoBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFFF3F6FA),
              OrdoColors.night,
              const Color(0xFFDCE4F0),
            ],
          ),
        ),
      ),
      RepaintBoundary(
        child: CustomPaint(painter: _ContoursPainter(OrdoColors.indigo)),
      ),
      child,
    ],
  );
}

class _ContoursPainter extends CustomPainter {
  _ContoursPainter(this.color);

  final Color color;

  // center x, center y (share of the size), phase.
  static const _hills = [
    (0.12, 0.18, 0.0),
    (0.78, 0.10, 1.7),
    (0.92, 0.78, 3.1),
    (0.30, 0.92, 4.4),
    (0.55, 0.48, 2.3),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color.withValues(alpha: 0.07)
      ..isAntiAlias = true;
    final step = size.shortestSide * 0.045;
    final maxR = size.longestSide * 0.55;
    for (final (hx, hy, phase) in _hills) {
      final c = Offset(size.width * hx, size.height * hy);
      for (var r = step; r < maxR; r += step) {
        final path = Path();
        const n = 96;
        for (var i = 0; i <= n; i++) {
          final t = i / n * 2 * math.pi;
          final wobble =
              1 +
              0.16 * math.sin(3 * t + phase + r / maxR * 2) +
              0.07 * math.sin(5 * t - phase * 1.3) +
              0.04 * math.sin(9 * t + r / step);
          final p = c + Offset(math.cos(t), math.sin(t)) * (r * wobble);
          if (i == 0) {
            path.moveTo(p.dx, p.dy);
          } else {
            path.lineTo(p.dx, p.dy);
          }
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_ContoursPainter old) => old.color != color;
}
