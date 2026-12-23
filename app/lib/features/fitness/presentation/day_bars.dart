import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/habit.dart';

/// A bar that grows to its [height].
class GrowBar extends StatelessWidget {
  const GrowBar({
    required this.height,
    required this.color,
    this.maxWidth = double.infinity,
    super.key,
  });

  final double height;
  final Color color;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 4, end: math.max(4, height)),
    duration: motion(context, 700),
    curve: Curves.easeOutCubic,
    builder: (_, h, _) => Container(
      height: h,
      constraints: BoxConstraints(maxWidth: maxWidth),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
    ),
  );
}

/// The day under a bar. Always as tall, so that the bars stay level.
class BarLabel extends StatelessWidget {
  const BarLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 18,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, style: Theme.of(context).textTheme.bodySmall),
    ),
  );
}

/// Two weeks of how much was done of a counted habit.
class AmountDays extends StatelessWidget {
  const AmountDays({required this.progress, required this.color, super.key});

  final HabitProgress progress;
  final Color color;

  static const int _days = 14;
  static const double _height = 96;

  @override
  Widget build(BuildContext context) {
    final h = progress.habit;
    final from = addDays(progress.today, 1 - _days);
    final amounts = [
      for (var i = 0; i < _days; i++) progress.amountOn(addDays(from, i)),
    ];
    final most = amounts.fold(h.dailyAmount, math.max);
    final average = amounts.reduce((a, b) => a + b) / _days;
    final small = Theme.of(context).textTheme.bodySmall;
    final day = DateFormat('d', 'es');
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader('Últimos $_days días'),
          const SizedBox(height: 4),
          Text(
            '${h.name}: en promedio ${average.toStringAsFixed(1)} de '
            '${h.dailyAmount} ${h.unit}',
            style: small,
          ),
          const SizedBox(height: OrdoSpace.sm),
          ExcludeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, amount) in amounts.indexed)
                  Expanded(
                    child: Tooltip(
                      message: '$amount ${unitFor(h.unit, amount)}',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GrowBar(
                              height: _height * amount / most,
                              maxWidth: 28,
                              color: amount == 0
                                  ? OrdoColors.glassStrong
                                  : progress.doneOn(addDays(from, i))
                                  ? color
                                  : color.withValues(alpha: 0.45),
                            ),
                            const SizedBox(height: 6),
                            BarLabel(day.format(addDays(from, i))),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
