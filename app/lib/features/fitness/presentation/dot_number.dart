import 'package:flutter/material.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/motion.dart';

/// A number made of lights, which turn on one after the other when it changes.
class DotNumber extends StatelessWidget {
  const DotNumber(this.value, {this.height = 84, this.color, super.key});

  final int value;
  final double height;
  final Color? color;

  static const rows = 7;
  static const columns = 5;

  @override
  Widget build(BuildContext context) {
    final digits = '$value';
    final cell = height / rows;
    return Semantics(
      label: digits,
      child: TweenAnimationBuilder<double>(
        key: ValueKey(value),
        tween: Tween(begin: 0, end: 1),
        duration: motion(context, 600),
        builder: (_, t, _) => CustomPaint(
          size: Size(
            cell * (digits.length * (columns + 1) - 1),
            height,
          ),
          painter: _DotsPainter(
            digits: digits,
            progress: t,
            on: color ?? OrdoColors.accent,
            off: OrdoColors.glassStrong,
          ),
        ),
      ),
    );
  }
}

/// Five bits a row, seven rows a digit.
const List<List<int>> _digits = [
  [14, 17, 17, 17, 17, 17, 14],
  [4, 12, 4, 4, 4, 4, 14],
  [14, 17, 1, 2, 4, 8, 31],
  [31, 2, 4, 2, 1, 17, 14],
  [2, 6, 10, 18, 31, 2, 2],
  [31, 16, 30, 1, 1, 17, 14],
  [6, 8, 16, 30, 17, 17, 14],
  [31, 1, 2, 4, 8, 8, 8],
  [14, 17, 17, 14, 17, 17, 14],
  [14, 17, 17, 15, 1, 2, 12],
];

class _DotsPainter extends CustomPainter {
  const _DotsPainter({
    required this.digits,
    required this.progress,
    required this.on,
    required this.off,
  });

  final String digits;
  final double progress;
  final Color on;
  final Color off;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.height / DotNumber.rows;
    for (final (i, char) in digits.split('').indexed) {
      final rows = _digits[int.parse(char)];
      for (var y = 0; y < DotNumber.rows; y++) {
        for (var x = 0; x < DotNumber.columns; x++) {
          final lit = rows[y] & (1 << (DotNumber.columns - 1 - x)) != 0;
          // From the top left corner.
          final t = lit
              ? ((progress * 2 - (x + y) / 11) / 0.6).clamp(0.0, 1.0)
              : 0.0;
          canvas.drawCircle(
            Offset(
              (i * (DotNumber.columns + 1) + x + 0.5) * cell,
              (y + 0.5) * cell,
            ),
            cell * (0.26 + 0.14 * t),
            Paint()..color = Color.lerp(off.withValues(alpha: 0.6), on, t)!,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) =>
      old.progress != progress || old.digits != digits || old.on != on;
}
