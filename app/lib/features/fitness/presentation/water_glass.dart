import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:ordo/app/theme.dart';

/// A glass filled up to [level]. The water moves when it changes and then
/// comes to rest, so nothing is drawn while nobody touches it.
class WaterGlass extends StatefulWidget {
  const WaterGlass({
    required this.level,
    this.width = 96,
    this.height = 132,
    super.key,
  });

  /// 0 to 1.
  final double level;
  final double width;
  final double height;

  @override
  State<WaterGlass> createState() => _WaterGlassState();
}

class _WaterGlassState extends State<WaterGlass>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  double _from = 0;

  /// Up to which part of the animation it fills; then it only settles.
  static const _filling = Interval(0, 0.4, curve: Curves.easeOutCubic);

  double _levelTo(double to) =>
      ui.lerpDouble(_from, to, _filling.transform(_c.value))!;

  void _pour() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else {
      unawaited(_c.forward(from: 0));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isDismissed) _pour();
  }

  @override
  void didUpdateWidget(WaterGlass old) {
    super.didUpdateWidget(old);
    if (old.level != widget.level) {
      _from = _levelTo(old.level);
      _pour();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) => CustomPaint(
        size: Size(widget.width, widget.height),
        painter: _GlassPainter(
          level: _levelTo(widget.level.clamp(0, 1)),
          time: _c.value,
          water: OrdoColors.sky,
          glass: OrdoColors.glassStrong,
          edge: OrdoColors.textMuted,
        ),
      ),
    ),
  );
}

class _GlassPainter extends CustomPainter {
  const _GlassPainter({
    required this.level,
    required this.time,
    required this.water,
    required this.glass,
    required this.edge,
  });

  final double level;

  /// 0 to 1, the water still at 1.
  final double time;
  final Color water;
  final Color glass;
  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndCorners(
      Offset.zero & size,
      topLeft: const Radius.circular(8),
      topRight: const Radius.circular(8),
      bottomLeft: Radius.circular(size.width * 0.24),
      bottomRight: Radius.circular(size.width * 0.24),
    );
    canvas
      ..drawRRect(shape, Paint()..color = glass.withValues(alpha: 0.5))
      ..save()
      ..clipRRect(shape);
    if (level > 0) {
      // Never to the rim, or the waves would not be seen.
      final top = size.height * (1 - level * 0.9);
      final calm = 1 - time;
      _wave(canvas, size, top, calm, 1.4, water.withValues(alpha: 0.45));
      _wave(canvas, size, top + 3, calm, 0, water);
      if (time < 0.8) _bubbles(canvas, size, top);
    }
    canvas
      ..restore()
      ..drawRRect(
        shape.deflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = edge.withValues(alpha: 0.6),
      );
  }

  void _wave(
    Canvas canvas,
    Size size,
    double top,
    double calm,
    double shift,
    Color color,
  ) {
    final height = 1.5 + size.height * 0.045 * calm;
    final path = Path()..moveTo(0, size.height);
    for (var x = 0.0; x <= size.width + 4; x += 4) {
      path.lineTo(
        x,
        top +
            height *
                math.sin(
                  x / size.width * 2 * math.pi + shift + time * 5 * math.pi,
                ),
      );
    }
    path
      ..lineTo(size.width + 4, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _bubbles(Canvas canvas, Size size, double top) {
    final t = time / 0.8;
    for (final (x, delay, r) in const [
      (0.3, 0.0, 3.0),
      (0.55, 0.15, 2.0),
      (0.7, 0.3, 3.5),
      (0.42, 0.45, 2.5),
    ]) {
      final own = ((t - delay) / 0.55).clamp(0.0, 1.0);
      if (own == 0 || own == 1) continue;
      canvas.drawCircle(
        Offset(
          size.width * x + 3 * math.sin(own * 9),
          ui.lerpDouble(size.height, top + 6, own)!,
        ),
        r,
        Paint()..color = Colors.white.withValues(alpha: 0.5 * (1 - own)),
      );
    }
  }

  @override
  bool shouldRepaint(_GlassPainter old) =>
      old.level != level || old.time != time || old.water != water;
}
