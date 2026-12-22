import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:ordo/app/theme.dart';

/// Five stars, [stars] of them lit.
class StarRating extends StatelessWidget {
  const StarRating(this.stars, {this.size = 22, this.progress = 1, super.key});

  /// Gold in both modes: the palette's yellow is brown on light, for text.
  static const gold = Color(0xFFF5B301);

  final int stars;
  final double size;

  /// 0 to 1: the stars pop in one after the other.
  final double progress;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$stars de 5 estrellas',
    child: ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 5; i++)
            SizedBox.square(
              dimension: size * 1.12,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(
                    Icons.star_rounded,
                    size: size,
                    color: OrdoColors.glassStrong,
                  ),
                  if (i < stars)
                    () {
                      // Each star takes two fifths, so they overlap a little.
                      final t = ((progress - i * 0.15) / 0.4).clamp(0.0, 1.0);
                      return Transform.rotate(
                        angle: (1 - t) * -math.pi / 3,
                        child: Transform.scale(
                          scale: Curves.elasticOut.transform(t),
                          child: Icon(
                            Icons.star_rounded,
                            size: size,
                            color: gold,
                          ),
                        ),
                      );
                    }(),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
