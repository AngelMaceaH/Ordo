import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/progress_ring.dart';
import 'package:ordo/app/ui/stat_tile.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/month_insights.dart';

const String _locale = 'es_419';

String _money(Money m) => m.format(locale: _locale);

String _monthName(DateTime m) => DateFormat.MMMM('es').format(m);

/// Four headline KPIs of the month: balance, savings rate, daily pace and
/// projection. Lays out 4, 2 or 1 per row depending on the width.
class KpiStrip extends StatelessWidget {
  const KpiStrip({required this.insights, required this.month, super.key});

  final MonthInsights insights;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final i = insights;
    final net = i.net;
    final rate = i.savingsRatePct;
    final change = i.expenseChangePct;
    final prevName = _monthName(DateTime(month.year, month.month - 1));
    final closed = i.daysElapsed >= i.daysInMonth;
    final monthEnd = DateFormat(
      'd MMM',
      'es',
    ).format(DateTime(month.year, month.month + 1, 0));

    final tiles = [
      StatTile(
        key: const Key('kpi.balance'),
        icon: Icons.account_balance_wallet_outlined,
        color: net.minorUnits >= 0 ? OrdoColors.income : OrdoColors.expense,
        label: 'Balance',
        value: '${net.minorUnits >= 0 ? '+' : ''}${_money(net)}',
        valueColor: net.minorUnits >= 0
            ? OrdoColors.income
            : OrdoColors.expense,
        caption: 'ingresos − gastos',
      ),
      StatTile(
        key: const Key('kpi.savings'),
        icon: Icons.savings_outlined,
        color: OrdoColors.mint,
        label: 'Ahorro',
        value: rate == null ? '—' : '$rate%',
        caption: rate == null ? 'Aún sin ingresos' : 'de tus ingresos',
        trailing: rate == null
            ? null
            : ProgressRing(
                value: (rate / 100).clamp(0.0, 1.0),
                size: 46,
                stroke: 6,
                color: OrdoColors.mint,
              ),
      ),
      StatTile(
        key: const Key('kpi.daily'),
        icon: Icons.today_outlined,
        color: OrdoColors.indigoLight,
        label: 'Gasto diario',
        value: _money(i.dailyAverage),
        caption: i.daysElapsed == 0
            ? 'El mes no ha empezado'
            : 'promedio en ${i.daysElapsed} '
                  '${i.daysElapsed == 1 ? 'día' : 'días'}',
      ),
      StatTile(
        key: const Key('kpi.projection'),
        icon: Icons.trending_up,
        color: OrdoColors.warning,
        // Projected spending at the month's last day.
        label: closed ? 'Gasto total' : 'Proyección al $monthEnd',
        value: _money(i.projectedExpense),
        caption: change == null
            ? (closed ? 'Mes cerrado' : 'al ritmo actual')
            : '${change.abs()}% vs $prevName',
        captionIcon: change == null
            ? null
            : (change > 0 ? Icons.arrow_upward : Icons.arrow_downward),
        captionColor: change == null
            ? null
            : (change > 0 ? OrdoColors.expense : OrdoColors.income),
      ),
    ];

    return LayoutBuilder(
      builder: (_, c) {
        final perRow = c.maxWidth >= 900 ? 4 : 2;
        const gap = 16.0;
        final w = (c.maxWidth - gap * (perRow - 1)) / perRow;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final t in tiles) SizedBox(width: w, child: t),
          ],
        );
      },
    );
  }
}

/// Bars of the expense of each day of the month, with the average line.
/// Hovering (or tapping) a bar shows that day's amount.
class DailySpendCard extends StatefulWidget {
  const DailySpendCard({
    required this.insights,
    required this.month,
    super.key,
  });

  final MonthInsights insights;
  final DateTime month;

  @override
  State<DailySpendCard> createState() => _DailySpendCardState();
}

class _DailySpendCardState extends State<DailySpendCard> {
  int? _hover;

  void _point(Offset at, double width, int days) {
    final d = (at.dx / (width / days)).floor().clamp(0, days - 1);
    if (d != _hover) setState(() => _hover = d);
  }

  @override
  Widget build(BuildContext context) {
    final insights = widget.insights;
    final month = widget.month;
    final daily = insights.dailyExpense;
    var maxDay = 0;
    for (var d = 1; d < daily.length; d++) {
      if (daily[d] > daily[maxDay]) maxDay = d;
    }
    final now = DateTime.now();
    final today = now.year == month.year && now.month == month.month
        ? now.day - 1
        : null;
    final hasData = daily[maxDay] > 0;
    final peak = Money(daily[maxDay], insights.currency);
    final peakDate = DateFormat("d 'de' MMM", 'es').format(
      DateTime(month.year, month.month, maxDay + 1),
    );

    return GlassCard(
      key: const Key('home.daily'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardHeader(
            'Gasto por día',
            icon: Icons.bar_chart_rounded,
            trailing: hasData
                ? GlassPill(
                    color: OrdoColors.expense,
                    child: Text('Máx ${_money(peak)} · $peakDate'),
                  )
                : null,
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 150,
            child: LayoutBuilder(
              builder: (_, c) {
                final hover = _hover;
                final slot = c.maxWidth / daily.length;
                const tipWidth = 150.0;
                return MouseRegion(
                  onHover: (e) =>
                      _point(e.localPosition, c.maxWidth, daily.length),
                  onExit: (_) => setState(() => _hover = null),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (e) =>
                        _point(e.localPosition, c.maxWidth, daily.length),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: 1),
                            duration: const Duration(milliseconds: 1100),
                            curve: Curves.easeOutCubic,
                            builder: (_, t, _) => CustomPaint(
                              painter: _BarsPainter(
                                values: daily,
                                average: insights.dailyAverage.minorUnits,
                                highlight: today,
                                peak: hasData ? maxDay : null,
                                hover: hover,
                                progress: t,
                              ),
                            ),
                          ),
                        ),
                        if (hover != null)
                          Positioned(
                            key: const Key('home.daily.tip'),
                            top: -6,
                            left: (slot * (hover + 0.5) - tipWidth / 2).clamp(
                              0,
                              math.max(0, c.maxWidth - tipWidth),
                            ),
                            width: tipWidth,
                            child: IgnorePointer(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: OrdoColors.sheet,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: OrdoColors.glassBorder,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      DateFormat("EEE d 'de' MMM", 'es').format(
                                        DateTime(
                                          month.year,
                                          month.month,
                                          hover + 1,
                                        ),
                                      ),
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                    Text(
                                      daily[hover] == 0
                                          ? 'Sin gastos'
                                          : _money(
                                              Money(
                                                daily[hover],
                                                insights.currency,
                                              ),
                                            ),
                                      style: sora(14, FontWeight.w700),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final d in {1, 8, 15, 22, daily.length})
                Text('$d', style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(width: 14, height: 2, color: OrdoColors.warning),
              const SizedBox(width: 8),
              Text(
                'Promedio ${_money(insights.dailyAverage)} por día',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.values,
    required this.average,
    required this.highlight,
    required this.peak,
    required this.progress,
    this.hover,
  });

  final int? hover;
  final List<int> values;
  final int average;
  final int? highlight;
  final int? peak;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final maxV = values.fold(0, math.max);
    final n = values.length;
    final slot = size.width / n;
    final barW = math.max(2, slot * 0.58).toDouble();
    final track = Paint()..color = OrdoColors.glass;

    for (var d = 0; d < n; d++) {
      final x = d * slot + (slot - barW) / 2;
      final r = Radius.circular(barW / 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, 0, barW, size.height), r),
        d == hover ? (Paint()..color = OrdoColors.glassBorder) : track,
      );
      if (maxV == 0 || values[d] == 0) continue;
      // Stagger: each bar starts a little after the previous one.
      final local = ((progress * 1.4) - d / n * 0.4).clamp(0.0, 1.0);
      final h = math.max(barW, size.height * values[d] / maxV * local);
      final rect = Rect.fromLTWH(x, size.height - h, barW, h);
      final color = d == highlight
          ? OrdoColors.mint
          : d == peak
          ? OrdoColors.expense
          : OrdoColors.indigoLight;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, r),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color, color.withValues(alpha: 0.35)],
          ).createShader(rect),
      );
    }

    if (maxV > 0 && average > 0) {
      final y = size.height - size.height * average / maxV * progress;
      final dash = Paint()
        ..color = OrdoColors.warning
        ..strokeWidth = 1.5;
      for (var x = 0.0; x < size.width; x += 8) {
        canvas.drawLine(Offset(x, y), Offset(x + 4, y), dash);
      }
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.progress != progress ||
      old.hover != hover ||
      old.values != values ||
      old.average != average ||
      old.highlight != highlight;
}

/// Ranked spending buckets with a proportional bar (merchants or accounts).
class SpendRankCard extends StatelessWidget {
  const SpendRankCard({
    required this.title,
    required this.icon,
    required this.buckets,
    required this.empty,
    super.key,
  });

  final String title;
  final IconData icon;
  final List<SpendBucket> buckets;
  final String empty;

  @override
  Widget build(BuildContext context) {
    final top = buckets.isEmpty ? 0 : buckets.first.total.minorUnits;
    final muted = Theme.of(context).textTheme.bodySmall;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardHeader(title, icon: icon),
          const SizedBox(height: 14),
          if (buckets.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(empty, style: muted),
            ),
          for (final (i, b) in buckets.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 22,
                        child: Text(
                          '${i + 1}',
                          style: sora(13, FontWeight.w700).copyWith(
                            color: i == 0
                                ? OrdoColors.mint
                                : OrdoColors.textFaint,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          b.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sora(14, FontWeight.w600),
                        ),
                      ),
                      Text(
                        '${b.count} mov.',
                        style: muted,
                      ),
                      const SizedBox(width: 12),
                      Text(_money(b.total), style: sora(14, FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(left: 22),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(
                          begin: 0,
                          end: top == 0 ? 0 : b.total.minorUnits / top,
                        ),
                        duration: Duration(milliseconds: 700 + i * 120),
                        curve: Curves.easeOutCubic,
                        builder: (_, f, _) => LinearProgressIndicator(
                          value: f,
                          minHeight: 6,
                          backgroundColor: OrdoColors.glass,
                          color: i == 0
                              ? OrdoColors.mint
                              : OrdoColors.indigoLight,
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

/// Loan installments coming up.
class UpcomingPaymentsCard extends StatelessWidget {
  const UpcomingPaymentsCard({required this.payments, super.key});

  final List<UpcomingPayment> payments;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return GlassCard(
      key: const Key('home.upcoming'),
      tint: OrdoColors.warning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardHeader('Próximos pagos', icon: Icons.event_note_outlined),
          const SizedBox(height: 12),
          for (final p in payments)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  const IconTile(
                    Icons.request_quote_outlined,
                    color: OrdoColors.warning,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.account.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sora(14, FontWeight.w600),
                        ),
                        Text(
                          DateFormat("EEEE d 'de' MMMM", 'es').format(p.due),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(_money(p.amount), style: sora(14, FontWeight.w700)),
                      const SizedBox(height: 4),
                      GlassPill(
                        color: p.daysLeft(now) <= 3
                            ? OrdoColors.expense
                            : OrdoColors.warning,
                        child: Text(switch (p.daysLeft(now)) {
                          0 => 'Hoy',
                          1 => 'Mañana',
                          final d => 'En $d días',
                        }),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
