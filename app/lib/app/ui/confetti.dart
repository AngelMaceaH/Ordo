import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Bits of paper thrown up from both sides that fall and fade out.
class ConfettiPainter extends CustomPainter {
  const ConfettiPainter({required this.progress, required this.colors});

  static const _count = 110;

  final double progress;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    // The same bits on every frame.
    final random = math.Random(11);
    final fade = progress < 0.7 ? 1.0 : (1 - progress) / 0.3;
    for (var i = 0; i < _count; i++) {
      final left = i.isEven;
      final speedX = (0.15 + random.nextDouble() * 0.75) * size.width;
      final speedY = (0.9 + random.nextDouble() * 1.1) * size.height;
      final spin = (random.nextDouble() - 0.5) * 24;
      final width = 6 + random.nextDouble() * 5;
      final height = 4 + random.nextDouble() * 9;
      final color = colors[random.nextInt(colors.length)];
      final x = left ? speedX * progress : size.width - speedX * progress;
      final y =
          size.height * 0.75 -
          speedY * progress +
          size.height * 1.9 * progress * progress;
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(spin * progress)
        // Turns over as it falls.
        ..scale(1, math.cos(spin * progress * 1.7))
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: width,
              height: height,
            ),
            const Radius.circular(2),
          ),
          Paint()..color = color.withValues(alpha: fade),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(ConfettiPainter old) => old.progress != progress;
}
