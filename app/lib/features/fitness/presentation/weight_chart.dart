import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/weight.dart';

/// Each weight as a dot, the trend as a line and the target as a dashed one.
class WeightChart extends StatefulWidget {
  const WeightChart({
    required this.entries,
    required this.unit,
    this.target,
    this.height = 220,
    super.key,
  });

  /// Not empty, from the oldest to the newest.
  final List<WeightEntry> entries;
  final WeightUnit unit;
  final int? target;
  final double height;

  @override
  State<WeightChart> createState() => _WeightChartState();
}

class _WeightChartState extends State<WeightChart> {
  int? _at;

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    final unit = widget.unit;
    final trend = weightTrend(entries);
    final values = [
      for (final e in entries) e.grams,
      ?widget.target,
    ];
    // Room around, so that small changes do not look like cliffs.
    final low = values.reduce(math.min) - unit.grams * 2;
    final high = values.reduce(math.max) + unit.grams * 2;
    final shown = math.min(_at ?? entries.length - 1, entries.length - 1);
    final small = Theme.of(context).textTheme.bodySmall;
    final span = daysBetween(entries.first.day, entries.last.day);
    double x(int i) =>
        span == 0 ? 0.5 : daysBetween(entries.first.day, entries[i].day) / span;
    final date = DateFormat('d MMM y', 'es');
    return Semantics(
      label:
          'Peso del ${date.format(entries.first.day)} al '
          '${date.format(entries.last.day)}: de '
          '${unit.format(entries.first.grams)} a '
          '${unit.format(entries.last.grams)}',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${date.format(entries[shown].day)}: '
              '${unit.format(entries[shown].grams)} · tendencia '
              '${unit.format(trend[shown].round())}',
              style: small,
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: widget.height,
              child: Row(
                children: [
                  SizedBox(
                    width: 44,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final v in [high, (high + low) / 2, low])
                          Text(
                            (v / unit.grams).round().toString(),
                            style: small,
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (_, c) {
                        void point(Offset p) {
                          final at = p.dx / c.maxWidth;
                          var best = 0;
                          for (var i = 1; i < entries.length; i++) {
                            if ((x(i) - at).abs() < (x(best) - at).abs()) {
                              best = i;
                            }
                          }
                          setState(() => _at = best);
                        }

                        return MouseRegion(
                          onHover: (e) => point(e.localPosition),
                          onExit: (_) => setState(() => _at = null),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (e) => point(e.localPosition),
                            child: CustomPaint(
                              size: Size.infinite,
                              painter: _WeightPainter(
                                dots: [
                                  for (final (i, e) in entries.indexed)
                                    Offset(
                                      x(i),
                                      1 - (e.grams - low) / (high - low),
                                    ),
                                ],
                                trend: [
                                  for (final (i, t) in trend.indexed)
                                    Offset(x(i), 1 - (t - low) / (high - low)),
                                ],
                                target: switch (widget.target) {
                                  final t? => 1 - (t - low) / (high - low),
                                  null => null,
                                },
                                at: shown,
                                line: OrdoColors.accent,
                                dot: OrdoColors.textFaint,
                                grid: OrdoColors.glassBorder,
                                goal: OrdoColors.mint,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Positions from 0 to 1 in both axes.
class _WeightPainter extends CustomPainter {
  const _WeightPainter({
    required this.dots,
    required this.trend,
    required this.target,
    required this.at,
    required this.line,
    required this.dot,
    required this.grid,
    required this.goal,
  });

  final List<Offset> dots;
  final List<Offset> trend;
  final double? target;
  final int at;
  final Color line;
  final Color dot;
  final Color grid;
  final Color goal;

  static const double _pad = 8;

  @override
  void paint(Canvas canvas, Size size) {
    Offset spot(Offset o) =>
        Offset(_pad + o.dx * (size.width - _pad * 2), o.dy * size.height);
    final thin = Paint()..color = grid;
    for (final y in [0.0, 0.5, 1.0]) {
      canvas.drawLine(
        Offset(0, y * size.height),
        Offset(size.width, y * size.height),
        thin,
      );
    }
    if (target case final t?) {
      final dash = Paint()
        ..color = goal
        ..strokeWidth = 1.5;
      for (var x = 0.0; x < size.width; x += 10) {
        canvas.drawLine(
          Offset(x, t * size.height),
          Offset(math.min(x + 5, size.width), t * size.height),
          dash,
        );
      }
    }
    final path = Path()..moveTo(spot(trend.first).dx, spot(trend.first).dy);
    for (final p in trend.skip(1)) {
      path.lineTo(spot(p).dx, spot(p).dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.5,
    );
    for (final (i, d) in dots.indexed) {
      canvas.drawCircle(
        spot(d),
        i == at ? 5 : 3,
        Paint()..color = i == at ? line : dot,
      );
    }
  }

  @override
  bool shouldRepaint(_WeightPainter old) => true;
}
