import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';

/// Every day of the last months as a square, stronger the more habits were
/// done. As many weeks as fit, up to a year.
class ConstancyCard extends ConsumerStatefulWidget {
  const ConstancyCard({super.key});

  @override
  ConsumerState<ConstancyCard> createState() => _ConstancyCardState();
}

class _ConstancyCardState extends ConsumerState<ConstancyCard> {
  static const double _cell = 18;
  static const double _gap = 4;
  static const int _least = 13;
  static const int _most = 53;

  DateTime? _day;

  @override
  Widget build(BuildContext context) {
    final habits = ref.watch(habitProgressProvider).value ?? const [];
    if (habits.every((h) => h.days.isEmpty)) return const SizedBox.shrink();
    final today = ref.watch(todayProvider);
    final small = Theme.of(context).textTheme.bodySmall;
    final day = _day ?? today;
    // Since the first day marked, not a wall of empty squares before it.
    final first = [
      for (final h in habits) ?h.first,
    ].reduce((a, b) => a.isBefore(b) ? a : b);
    final wanted = (daysBetween(mondayOf(first), today) ~/ 7 + 1).clamp(
      _least,
      _most,
    );
    final shown = doneOf(habits, day);
    final when = day == today
        ? 'Hoy'
        : toBeginningOfSentenceCase(
            DateFormat("EEEE d 'de' MMMM", 'es').format(day),
          );
    final what = shown.of == 0
        ? 'aún sin hábitos'
        : '${shown.done} de ${shown.of} hábitos';
    return Padding(
      padding: const EdgeInsets.only(bottom: OrdoSpace.lg),
      child: GlassCard(
        key: const Key('progress.constancy'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const CardHeader('Tu constancia'),
            const SizedBox(height: 4),
            Text(
              '$when: $what',
              key: const Key('constancy.day'),
              style: small,
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (_, c) {
                final fit = (c.maxWidth + _gap) ~/ (_cell + _gap);
                final weeks = math.max(1, math.min(fit, wanted));
                final from = addDays(mondayOf(today), -7 * (weeks - 1));
                final days = [
                  for (var i = 0; i <= daysBetween(from, today); i++)
                    doneOf(habits, addDays(from, i)),
                ];
                final full = days.where((d) => d.of > 0 && d.done == d.of);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      label:
                          'Las últimas $weeks semanas: ${full.length} días con '
                          'todos tus hábitos',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (e) {
                          final week = e.localPosition.dx ~/ (_cell + _gap);
                          final row = e.localPosition.dy ~/ (_cell + _gap);
                          final i = week * 7 + row.clamp(0, 6);
                          if (i < days.length) {
                            setState(() => _day = addDays(from, i));
                          }
                        },
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: 1),
                          duration: motion(context, 700),
                          curve: Curves.easeOutCubic,
                          builder: (_, t, _) => CustomPaint(
                            size: Size(c.maxWidth, 7 * (_cell + _gap) - _gap),
                            painter: _SquaresPainter(
                              days: days,
                              chosen: daysBetween(from, day),
                              progress: t,
                              color: OrdoColors.accent,
                              empty: OrdoColors.glassStrong,
                              ring: OrdoColors.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${full.length} ${full.length == 1 ? 'día' : 'días'} con '
                      'todo hecho en $weeks semanas',
                      style: small,
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SquaresPainter extends CustomPainter {
  _SquaresPainter({
    required this.days,
    required this.chosen,
    required this.progress,
    required this.color,
    required this.empty,
    required this.ring,
  });

  /// From a Monday.
  final List<({int done, int of})> days;
  final int chosen;
  final double progress;
  final Color color;
  final Color empty;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    const cell = _ConstancyCardState._cell;
    const step = cell + _ConstancyCardState._gap;
    for (final (i, d) in days.indexed) {
      // The weeks appear from the left.
      final t = (progress * days.length - i + 7).clamp(0, 7) / 7;
      if (t == 0) continue;
      final square = RRect.fromRectAndRadius(
        Rect.fromLTWH(i ~/ 7 * step, i % 7 * step, cell, cell),
        const Radius.circular(5),
      );
      final fill = d.done == 0
          ? empty
          : color.withValues(alpha: 0.25 + 0.75 * d.done / d.of);
      canvas.drawRRect(
        square,
        Paint()..color = fill.withValues(alpha: fill.a * t),
      );
      if (i == chosen) {
        canvas.drawRRect(
          square.deflate(0.75),
          Paint()
            ..color = ring
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SquaresPainter old) =>
      old.progress != progress ||
      old.chosen != chosen ||
      old.days != days ||
      old.color != color;
}
