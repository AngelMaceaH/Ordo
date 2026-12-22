import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:ordo/app/theme.dart';

/// Slowly drifting glow of the brand colors behind every screen, the "glass"
/// cards on top pick it up.
class AuroraBackground extends StatefulWidget {
  const AuroraBackground({required this.child, super.key});

  final Widget child;

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 40),
  );

  @override
  void initState() {
    super.initState();
    final reduceMotion = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (!reduceMotion) unawaited(_t.repeat());
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ColoredBox(color: OrdoColors.night),
      RepaintBoundary(
        child: CustomPaint(painter: _AuroraPainter(_t)),
      ),
      widget.child,
    ],
  );
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.t) : super(repaint: t);

  final Animation<double> t;

  static List<(Color, double, double, double, double, double)> get _blobs => [
    // color, base x, base y, radius (of shortest side), orbit, phase
    (OrdoColors.indigo, 0.15, 0.10, 0.95, 0.10, 0.0),
    (const Color(0xFF7C3AED), 0.90, 0.25, 0.75, 0.08, 2.1),
    (OrdoColors.mint, 0.75, 0.95, 0.70, 0.09, 4.2),
    (const Color(0xFF2563EB), 0.05, 0.85, 0.60, 0.07, 1.3),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final a = t.value * 2 * math.pi;
    final base = size.shortestSide;
    for (final (color, x, y, r, orbit, phase) in _blobs) {
      final c = Offset(
        size.width * (x + orbit * math.cos(a + phase)),
        size.height * (y + orbit * math.sin(a * 0.8 + phase)),
      );
      final radius = base * r;
      final alpha = color == OrdoColors.mint ? 0.22 : 0.42;
      canvas.drawCircle(
        c,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: c, radius: radius)),
      );
    }
    // Soft vignette keeps edges calm.
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          radius: 1.2,
          colors: [Colors.transparent, OrdoColors.night.withValues(alpha: 0.7)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_AuroraPainter old) => false;
}
