import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/month_insights.dart';

/// Expense of each day of the month; the highest day stands out. Pointing
/// at (or tapping) a bar shows that day's amount.
class DailyBars extends StatefulWidget {
  const DailyBars({
    required this.insights,
    required this.from,
    this.height = 120,
    this.hidden = false,
    super.key,
  });

  final MonthInsights insights;

  /// The month's first day.
  final DateTime from;
  final double height;

  /// Amounts hidden by the user: the shape shows, the figures do not.
  final bool hidden;

  @override
  State<DailyBars> createState() => _DailyBarsState();
}

class _DailyBarsState extends State<DailyBars> {
  int? _day;

  void _point(Offset at, double width, int days) {
    final d = (at.dx / (width / days)).floor().clamp(0, days - 1);
    if (d != _day) setState(() => _day = d);
  }

  DateTime _date(int day) {
    final from = widget.from;
    return DateTime(from.year, from.month, from.day + day);
  }

  String _text(int day) {
    final date = _date(day);
    final minor = widget.insights.dailyExpense[day];
    final amount = widget.hidden
        ? '••••'
        : minor == 0
        ? 'sin gastos'
        : Money(minor, widget.insights.currency).format(locale: 'es_419');
    return '${DateFormat("d 'de' MMM", 'es').format(date)}: $amount';
  }

  @override
  Widget build(BuildContext context) {
    final daily = widget.insights.dailyExpense;
    final small = Theme.of(context).textTheme.bodySmall;
    var peak = 0;
    for (var d = 1; d < daily.length; d++) {
      if (daily[d] > daily[peak]) peak = d;
    }
    final hasData = daily[peak] > 0;
    final shown = _day ?? (hasData ? peak : null);
    return Semantics(
      label: hasData
          ? 'Gráfica de gasto por día. El más alto, ${_text(peak)}'
          : 'Gráfica de gasto por día, sin gastos',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              shown == null
                  ? 'Sin gastos este mes'
                  : _day == null
                  ? 'Día más alto, ${_text(shown)}'
                  : _text(shown),
              key: const Key('daily.day'),
              style: small,
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: widget.height,
              child: LayoutBuilder(
                builder: (_, c) => MouseRegion(
                  onHover: (e) =>
                      _point(e.localPosition, c.maxWidth, daily.length),
                  onExit: (_) => setState(() => _day = null),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (e) =>
                        _point(e.localPosition, c.maxWidth, daily.length),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: motion(context, 600),
                      curve: Curves.easeOutCubic,
                      builder: (_, t, _) => CustomPaint(
                        size: Size.infinite,
                        painter: _BarsPainter(
                          values: daily,
                          strong: shown,
                          elapsed: widget.insights.daysElapsed,
                          progress: t,
                          color: OrdoColors.accent,
                          empty: OrdoColors.glassBorder,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final d in {
                  for (final d in [0, 7, 14, 21])
                    if (d < daily.length - 1) d,
                  daily.length - 1,
                })
                  Text('${_date(d).day}', style: small?.copyWith(fontSize: 11)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.values,
    required this.strong,
    required this.elapsed,
    required this.progress,
    required this.color,
    required this.empty,
  });

  final List<int> values;

  /// Day in full color (the pointed one or the peak).
  final int? strong;
  final int elapsed;
  final double progress;
  final Color color;
  final Color empty;

  @override
  void paint(Canvas canvas, Size size) {
    final top = values.fold(0, math.max);
    final slot = size.width / values.length;
    final width = slot * 0.7;
    for (final (d, v) in values.indexed) {
      final h = top == 0 || v == 0
          ? 3.0
          : math.max<double>(4, size.height * v / top * progress);
      final paint = Paint()
        ..color = v == 0 || d >= elapsed
            ? empty
            : d == strong
            ? color
            : color.withValues(alpha: 0.38);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            d * slot + (slot - width) / 2,
            size.height - h,
            width,
            h,
          ),
          Radius.circular(math.min(4, width / 2)),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.progress != progress ||
      old.strong != strong ||
      old.values != values ||
      old.color != color;
}
