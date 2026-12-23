import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:ordo/app/ui/motion.dart';

/// A night sky whose moon grows with the sleep: full at eight hours. The stars
/// twinkle for a moment each time it changes.
class NightSky extends StatefulWidget {
  const NightSky({
    required this.sleepMinutes,
    this.moon = 56,
    this.child,
    super.key,
  });

  final int? sleepMinutes;

  /// Its diameter.
  final double moon;

  /// Over the sky, always dark, so in light colors.
  final Widget? child;

  @override
  State<NightSky> createState() => _NightSkyState();
}

class _NightSkyState extends State<NightSky>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  void _twinkle() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else {
      unawaited(_c.forward(from: 0));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isDismissed) _twinkle();
  }

  @override
  void didUpdateWidget(NightSky old) {
    super.didUpdateWidget(old);
    if (old.sleepMinutes != widget.sleepMinutes) _twinkle();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(
      begin: 0,
      end: ((widget.sleepMinutes ?? 0) / (8 * 60)).clamp(0, 1),
    ),
    duration: motion(context, 1100),
    curve: Curves.easeOutCubic,
    builder: (_, phase, child) => AnimatedBuilder(
      animation: _c,
      builder: (_, child) => CustomPaint(
        painter: _SkyPainter(
          phase: phase,
          time: _c.value,
          moon: widget.moon,
          child: child != null,
        ),
        child: child,
      ),
      child: child,
    ),
    child: widget.child,
  );
}

class _SkyPainter extends CustomPainter {
  const _SkyPainter({
    required this.phase,
    required this.time,
    required this.moon,
    required this.child,
  });

  final double phase;
  final double time;
  final double moon;

  /// Whether something is written on it.
  final bool child;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(area)
      ..drawRect(
        area,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF14123A), Color(0xFF322B6B)],
          ).createShader(area),
      );
    // The same stars on every frame.
    final random = math.Random(7);
    final count = (size.width * size.height / 2600).clamp(8, 70).round();
    for (var i = 0; i < count; i++) {
      final at = Offset(
        random.nextDouble() * size.width,
        // Over the words, not behind them.
        random.nextDouble() * size.height * (child ? 0.55 : 1),
      );
      final own = random.nextDouble();
      final light =
          0.45 + 0.4 * math.sin((time * 3 + own) * 2 * math.pi) * (1 - time);
      canvas.drawCircle(
        at,
        0.6 + own * 1.1,
        Paint()..color = Colors.white.withValues(alpha: light),
      );
    }
    final r = moon / 2;
    final center = Offset(size.width - r - 20, r + 18);
    final disc = Path()..addOval(Rect.fromCircle(center: center, radius: r));
    canvas
      ..drawCircle(
        center,
        r * 1.5,
        Paint()
          ..color = const Color(0xFFFFF3C4).withValues(alpha: 0.22 * phase)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.5),
      )
      ..drawPath(disc, Paint()..color = const Color(0xFF4A4285));
    if (phase > 0) {
      // A shadow of the same size moves away as it fills.
      final lit = Path.combine(
        PathOperation.difference,
        disc,
        Path()..addOval(
          Rect.fromCircle(
            center: center - Offset(moon * phase, 0),
            radius: phase >= 1 ? 0 : r,
          ),
        ),
      );
      canvas.drawPath(lit, Paint()..color = const Color(0xFFFFF3C4));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SkyPainter old) =>
      old.phase != phase || old.time != time || old.moon != moon;
}
