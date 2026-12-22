import 'package:flutter/material.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/progress_ring.dart';

/// The Ordo mark (indigo tile, white ring, mint dot). With [animate] the ring
/// draws itself and the dot pops in.
class OrdoMark extends StatelessWidget {
  const OrdoMark({this.size = 40, this.animate = false, super.key});

  final double size;
  final bool animate;

  // The logo's ring ends at 305° of a full turn.
  static const double _sweep = 305 / 360;

  @override
  Widget build(BuildContext context) {
    final tile = BoxDecoration(
      color: OrdoColors.indigo,
      borderRadius: BorderRadius.circular(size * 0.24),
      boxShadow: [
        BoxShadow(
          color: OrdoColors.indigo.withValues(alpha: 0.55),
          blurRadius: size * 0.5,
        ),
      ],
    );
    Widget ring(double v, double dot) => CustomPaint(
      painter: RingPainter(
        value: v * _sweep,
        stroke: size * 0.13,
        color: Colors.white,
        dotColor: OrdoColors.mint,
        dotScale: dot,
      ),
    );
    return Container(
      width: size,
      height: size,
      decoration: tile,
      padding: EdgeInsets.all(size * 0.165),
      child: animate
          ? TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 1600),
              curve: Curves.easeInOutCubic,
              builder: (_, v, _) => ring(
                v,
                Curves.elasticOut.transform(((v - 0.75) / 0.25).clamp(0, 1)),
              ),
            )
          : ring(1, 1),
    );
  }
}

/// Mark plus the "Ordo" wordmark (Sora 700).
class OrdoLockup extends StatelessWidget {
  const OrdoLockup({this.size = 36, this.animate = false, super.key});

  final double size;
  final bool animate;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      OrdoMark(size: size, animate: animate),
      SizedBox(width: size * 0.32),
      Text('Ordo', style: sora(size * 0.72, FontWeight.w700, ls: -0.5)),
    ],
  );
}
