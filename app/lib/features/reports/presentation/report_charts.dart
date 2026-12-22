import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/motion.dart';

/// One slot of a [ReportBars] chart.
@immutable
final class BarSlot {
  const BarSlot({
    required this.values,
    required this.axisLabel,
    required this.detail,
    this.known = true,
  });

  /// Minor units, one per series.
  final List<int> values;

  /// Under the slot; empty for none.
  final String axisLabel;

  /// What the line above the chart says while it is pointed at.
  final String detail;

  /// Without records there is a gap, not a zero.
  final bool known;
}

/// Bars per slot, one or two series, with a light grid. Pointing at a slot
/// or tapping it shows its figures above.
class ReportBars extends StatefulWidget {
  const ReportBars({
    required this.slots,
    required this.colors,
    required this.axis,
    required this.semanticLabel,
    this.initial,
    this.height = 190,
    super.key,
  });

  final List<BarSlot> slots;
  final List<Color> colors;

  /// Text of a grid line.
  final String Function(int minor) axis;
  final String semanticLabel;

  /// Slot described before any is pointed at.
  final int? initial;
  final double height;

  @override
  State<ReportBars> createState() => _ReportBarsState();
}

class _ReportBarsState extends State<ReportBars> {
  int? _at;

  @override
  void didUpdateWidget(ReportBars old) {
    super.didUpdateWidget(old);
    if (old.slots.length != widget.slots.length) _at = null;
  }

  @override
  Widget build(BuildContext context) {
    final slots = widget.slots;
    final small = Theme.of(context).textTheme.bodySmall;
    final shown = _at ?? widget.initial;
    final top = niceTop(
      slots.fold(0, (m, s) => math.max(m, s.values.fold(0, math.max))),
    );
    return Semantics(
      label: widget.semanticLabel,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(shown == null ? '' : slots[shown].detail, style: small),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (_, c) {
                const gutter = 44.0;
                final width = c.maxWidth - gutter;
                final slot = width / slots.length;
                void point(Offset p) {
                  final i = ((p.dx - gutter) / slot).floor();
                  final at = i.clamp(0, slots.length - 1);
                  if (at != _at) setState(() => _at = at);
                }

                return MouseRegion(
                  onHover: (e) => point(e.localPosition),
                  onExit: (_) => setState(() => _at = null),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (e) => point(e.localPosition),
                    child: Column(
                      children: [
                        SizedBox(
                          height: widget.height,
                          child: Row(
                            children: [
                              SizedBox(
                                width: gutter,
                                child: _AxisLabels(top: top, text: widget.axis),
                              ),
                              Expanded(
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(begin: 0, end: 1),
                                  duration: motion(context, 500),
                                  curve: Curves.easeOutCubic,
                                  builder: (_, t, _) => CustomPaint(
                                    size: Size.infinite,
                                    painter: _BarsPainter(
                                      slots: slots,
                                      colors: widget.colors,
                                      top: top,
                                      progress: t,
                                      strong: shown,
                                      grid: OrdoColors.glassBorder,
                                      band: OrdoColors.glass,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.only(left: gutter),
                          child: SizedBox(
                            height: 18,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                for (final i in _labeled(slot))
                                  _axisText(i, slots[i], slot, width, small),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Twelve months on a phone: only their initials fit.
  bool _initials(double slot) =>
      slot < 34 && widget.slots.every((s) => s.axisLabel.isNotEmpty);

  /// Slots whose label has room after the one before it.
  List<int> _labeled(double slot) {
    final result = <int>[];
    for (final (i, s) in widget.slots.indexed) {
      if (s.axisLabel.isEmpty) continue;
      if (_initials(slot) ||
          result.isEmpty ||
          (i - result.last) * slot >= s.axisLabel.length * 7 + 8) {
        result.add(i);
      }
    }
    return result;
  }

  /// Centered under its slot, without leaving the chart.
  Widget _axisText(
    int i,
    BarSlot s,
    double slot,
    double width,
    TextStyle? style,
  ) {
    final initials = _initials(slot);
    final room = initials ? slot : math.max(slot, 48).toDouble();
    final left = ((i + 0.5) * slot - room / 2).clamp(
      0.0,
      math.max(0, width - room).toDouble(),
    );
    return Positioned(
      left: left,
      width: room,
      child: Text(
        initials ? s.axisLabel.substring(0, 1) : s.axisLabel,
        maxLines: 1,
        textAlign: room > slot && i == 0
            ? TextAlign.left
            : room > slot && i == widget.slots.length - 1
            ? TextAlign.right
            : TextAlign.center,
        style: style?.copyWith(fontSize: 11),
      ),
    );
  }
}

/// The smallest round number, with a round half, at or over [max].
int niceTop(int max) {
  if (max <= 0) return 0;
  var base = 1;
  while (base * 10 < max) {
    base *= 10;
  }
  for (final tenths in const [10, 20, 30, 40, 50, 60, 80, 100]) {
    final v = base * tenths ~/ 10;
    if (v >= max) return v;
  }
  return base * 10;
}

/// Zero, half and [top], level with the grid lines.
class _AxisLabels extends StatelessWidget {
  const _AxisLabels({required this.top, required this.text});

  final int top;
  final String Function(int) text;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(fontSize: 11, height: 1);
    Widget at(double y, int v) => Align(
      alignment: Alignment(-1, y),
      // «L200k» in big text is smaller, not cut to «L200».
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(text(v), softWrap: false, style: style),
      ),
    );
    return Stack(
      children: [
        if (top > 0) ...[at(-1, top), at(0, top ~/ 2)],
        at(1, 0),
      ],
    );
  }
}

void _paintGrid(Canvas canvas, Size size, Color color) {
  final line = Paint()
    ..color = color
    ..strokeWidth = 1;
  for (final y in [0.5, size.height / 2, size.height - 0.5]) {
    canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.slots,
    required this.colors,
    required this.top,
    required this.progress,
    required this.strong,
    required this.grid,
    required this.band,
  });

  final List<BarSlot> slots;
  final List<Color> colors;
  final int top;
  final double progress;
  final int? strong;
  final Color grid;
  final Color band;

  @override
  void paint(Canvas canvas, Size size) {
    final slot = size.width / slots.length;
    if (strong case final i?) {
      canvas.drawRect(
        Rect.fromLTWH(i * slot, 0, slot, size.height),
        Paint()..color = band,
      );
    }
    _paintGrid(canvas, size, grid);
    if (top == 0) return;
    const gap = 2.0;
    final n = colors.length;
    final bar = math.max<double>(
      1,
      math.min(28, (slot * 0.72 - gap * (n - 1)) / n),
    );
    final group = bar * n + gap * (n - 1);
    for (final (i, s) in slots.indexed) {
      if (!s.known) continue;
      for (final (j, v) in s.values.indexed) {
        if (v <= 0) continue;
        final h = math.max<double>(2, size.height * v / top * progress);
        final r = Radius.circular(math.min(4, bar / 2));
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(
              i * slot + (slot - group) / 2 + j * (bar + gap),
              size.height - h,
              bar,
              h,
            ),
            topLeft: r,
            topRight: r,
          ),
          Paint()..color = colors[j],
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.progress != progress ||
      old.strong != strong ||
      old.slots != slots ||
      old.grid != grid;
}

/// Running total of this period against the one before, day by day.
class PaceChart extends StatefulWidget {
  const PaceChart({
    required this.current,
    required this.previous,
    required this.days,
    required this.detail,
    required this.axis,
    required this.semanticLabel,
    super.key,
  });

  /// Running totals; [current] stops today.
  final List<int> current;
  final List<int> previous;

  /// Days of the longest of the two.
  final int days;

  /// The figures of a day (0-based).
  final String Function(int day) detail;
  final String Function(int minor) axis;
  final String semanticLabel;

  @override
  State<PaceChart> createState() => _PaceChartState();
}

class _PaceChartState extends State<PaceChart> {
  int? _at;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final top = niceTop(
      math.max(
        w.current.isEmpty ? 0 : w.current.last,
        w.previous.isEmpty ? 0 : w.previous.last,
      ),
    );
    final shown = _at ?? math.max(0, w.current.length - 1);
    return Semantics(
      label: w.semanticLabel,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(w.detail(shown), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            SizedBox(
              height: 150,
              child: Row(
                children: [
                  SizedBox(
                    width: 44,
                    child: _AxisLabels(top: top, text: w.axis),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (_, c) {
                        void point(Offset p) => setState(
                          () => _at = (p.dx / c.maxWidth * w.days)
                              .floor()
                              .clamp(0, w.days - 1),
                        );
                        return MouseRegion(
                          onHover: (e) => point(e.localPosition),
                          onExit: (_) => setState(() => _at = null),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (e) => point(e.localPosition),
                            child: CustomPaint(
                              size: Size.infinite,
                              painter: _PacePainter(
                                current: w.current,
                                previous: w.previous,
                                days: w.days,
                                top: top,
                                at: _at,
                                line: OrdoColors.accent,
                                past: OrdoColors.textFaint,
                                grid: OrdoColors.glassBorder,
                                surface: OrdoColors.card,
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

class _PacePainter extends CustomPainter {
  _PacePainter({
    required this.current,
    required this.previous,
    required this.days,
    required this.top,
    required this.at,
    required this.line,
    required this.past,
    required this.grid,
    required this.surface,
  });

  final List<int> current;
  final List<int> previous;
  final int days;
  final int top;
  final int? at;
  final Color line;
  final Color past;
  final Color grid;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    _paintGrid(canvas, size, grid);
    if (top == 0) return;
    Offset spot(List<int> v, int i) => Offset(
      days == 1 ? 0 : size.width * i / (days - 1),
      size.height * (1 - v[i] / top),
    );
    if (at case final i?) {
      final x = days == 1 ? 0.0 : size.width * i / (days - 1);
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()..color = grid,
      );
    }
    for (final (values, color) in [(previous, past), (current, line)]) {
      if (values.isEmpty) continue;
      final path = Path()..moveTo(spot(values, 0).dx, spot(values, 0).dy);
      for (var i = 1; i < values.length; i++) {
        final p = spot(values, i);
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2,
      );
    }
    if (current.isNotEmpty) {
      final end = spot(current, math.min(at ?? days, current.length - 1));
      canvas
        ..drawCircle(end, 6, Paint()..color = surface)
        ..drawCircle(end, 4, Paint()..color = line);
    }
  }

  @override
  bool shouldRepaint(_PacePainter old) =>
      old.at != at ||
      old.current != current ||
      old.previous != previous ||
      old.line != line;
}

/// A row of the [DayHeatmap].
@immutable
final class HeatRow {
  const HeatRow(this.label, this.values);

  final String label;

  /// Minor units per day of the month; null where there are no records.
  final List<int?> values;
}

/// Spending per day, a row per month and a column per day. The more was
/// spent the stronger the cell; days without records stay empty.
class DayHeatmap extends StatefulWidget {
  const DayHeatmap({
    required this.rows,
    required this.steps,
    required this.detail,
    required this.semanticLabel,
    super.key,
  });

  final List<HeatRow> rows;

  /// Lower limits of the second and later tones.
  final List<int> steps;
  final String Function(int row, int day) detail;
  final String semanticLabel;

  /// Tone of a day: 0 without spending, then one per step.
  static Color tone(int level, int levels) => level == 0
      ? OrdoColors.glass
      : Color.lerp(
          OrdoColors.card,
          OrdoColors.accent,
          0.3 + 0.7 * (level - 1) / math.max(1, levels - 1),
        )!;

  @override
  State<DayHeatmap> createState() => _DayHeatmapState();
}

class _DayHeatmapState extends State<DayHeatmap> {
  (int, int)? _at;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    final rows = widget.rows;
    final at = _at != null && _at!.$1 < rows.length ? _at : null;
    return Semantics(
      label: widget.semanticLabel,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              at == null
                  ? 'Señala un día para ver cuánto fue'
                  : widget.detail(at.$1, at.$2),
              style: small,
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (_, c) {
                const gutter = 32.0;
                final cell = (c.maxWidth - gutter) / 31;
                final height = cell.clamp(16.0, 24.0);
                void point(Offset p) {
                  final r = (p.dy / height).floor();
                  final d = ((p.dx - gutter) / cell).floor();
                  final inside =
                      r >= 0 &&
                      r < rows.length &&
                      d >= 0 &&
                      d < rows[r].values.length;
                  final next = inside ? (r, d) : null;
                  if (next != _at) setState(() => _at = next);
                }

                return MouseRegion(
                  onHover: (e) => point(e.localPosition),
                  onExit: (_) => setState(() => _at = null),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (e) => point(e.localPosition),
                    child: Column(
                      children: [
                        for (final (r, row) in rows.indexed)
                          SizedBox(
                            height: height,
                            child: Row(
                              children: [
                                SizedBox(
                                  width: gutter,
                                  child: Text(
                                    row.label,
                                    style: small?.copyWith(
                                      fontSize: 11,
                                      height: 1,
                                    ),
                                  ),
                                ),
                                for (final (d, v) in row.values.indexed)
                                  Container(
                                    width: cell - 2,
                                    height: height - 2,
                                    margin: const EdgeInsets.all(1),
                                    decoration: BoxDecoration(
                                      color: v == null
                                          ? null
                                          : DayHeatmap.tone(
                                              _level(v),
                                              widget.steps.length + 1,
                                            ),
                                      border: at == (r, d)
                                          ? Border.all(color: OrdoColors.text)
                                          : null,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  int _level(int v) =>
      v <= 0 ? 0 : 1 + widget.steps.where((s) => v >= s).length;
}
