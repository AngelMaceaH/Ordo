import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/app/ui/stat_tile.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/movements_page.dart';
import 'package:ordo/features/finance/presentation/spend_row.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';
import 'package:ordo/features/reports/domain/report.dart';
import 'package:ordo/features/reports/domain/report_period.dart';
import 'package:ordo/features/reports/presentation/report_charts.dart';
import 'package:ordo/features/reports/presentation/report_providers.dart';
import 'package:ordo/features/reports/presentation/report_text.dart';

/// A titled card of the report.
class ReportCard extends StatelessWidget {
  const ReportCard({
    required this.title,
    required this.child,
    this.note,
    super.key,
  });

  final String title;

  /// What the figures leave out, when it is not obvious.
  final String? note;
  final Widget child;

  @override
  Widget build(BuildContext context) => GlassCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CardHeader(title),
        if (note != null)
          Text(note!, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: OrdoSpace.xs),
        child,
      ],
    ),
  );
}

/// Colored dot and name of a series.
class _Key extends StatelessWidget {
  const _Key(this.color, this.label);

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(label, style: Theme.of(context).textTheme.bodySmall),
      ),
    ],
  );
}

/// The figures of the period, each next to what it was before.
class ReportFigures extends StatelessWidget {
  const ReportFigures({required this.report, required this.money, super.key});

  final Report report;
  final ReportMoney money;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final rate = r.savingsRatePct;
    final committed =
        r.byNature[SpendNature.fixed]! + r.byNature[SpendNature.installment]!;
    final projected = r.projectedExpense;
    final long =
        r.period.span == ReportSpan.year || r.period.span == ReportSpan.quarter;
    String change(int? pct, String without) => pct == null
        ? without
        : pct == 0
        ? 'igual que ${previousName(r.period.span)}'
        : '${pct.abs()}% ${pct > 0 ? 'más' : 'menos'} que '
              '${previousName(r.period.span)}';
    return KpiGrid(
      key: const Key('report.figures'),
      maxPerRow: 8,
      tiles: [
        StatTile(
          label: 'Ingresó',
          value: money(r.income),
          valueColor: OrdoColors.income,
          caption: change(
            r.incomeChangePct,
            r.income.isZero ? 'sin ingresos' : 'sin contar préstamos',
          ),
        ),
        StatTile(
          label: 'Gastaste',
          value: money(r.expense),
          caption: change(r.expenseChangePct, 'sin contar préstamos'),
          captionColor: (r.expenseChangePct ?? 0) > 0
              ? OrdoColors.expense
              : null,
        ),
        StatTile(
          key: const Key('report.net'),
          label: 'Balance',
          value: money(r.net),
          valueColor: r.net.isNegative ? OrdoColors.expense : OrdoColors.income,
          caption: 'ingresos menos gastos',
        ),
        StatTile(
          label: 'Ahorro',
          value: rate == null ? '—' : '$rate%',
          caption: rate == null ? 'aún sin ingresos' : 'de tus ingresos',
        ),
        StatTile(
          label: 'Promedio diario',
          value: money(r.dailyAverage),
          caption: 'en ${plural(r.coveredDays, 'día', 'días')} con datos',
        ),
        if (long)
          StatTile(
            label: 'Promedio al mes',
            value: r.monthlyAverage == null ? '—' : money(r.monthlyAverage!),
            caption: r.monthlyAverage == null
                ? 'cuando cierre un mes completo'
                : 'en meses completos',
          )
        else
          StatTile(
            label: 'Días sin gastar',
            value: '${r.noSpendDays}',
            caption: r.longestNoSpend > 1
                ? '${r.longestNoSpend} seguidos'
                : 'de ${r.coveredDays}',
          ),
        StatTile(
          label: 'Fijos y cuotas',
          value:
              '${percentOf(committed.minorUnits, r.expense.minorUnits) ?? 0}%',
          caption: 'del gasto, ${money(committed)}',
        ),
        if (r.isRunning)
          StatTile(
            label: 'Así cerrarías',
            value: projected == null ? '—' : money(projected),
            caption: projected == null
                ? 'faltan días para calcularlo'
                : 'de gasto, con lo fijo por venir',
          )
        else
          StatTile(
            label: 'Mayor gasto',
            value: r.largest.isEmpty ? '—' : money(r.largest.first.amount),
            caption: r.largest.isEmpty
                ? 'sin gastos'
                : transactionTitle(r.largest.first),
          ),
      ],
    );
  }
}

/// Income and spending over the period.
class TrendCard extends StatelessWidget {
  const TrendCard({required this.report, required this.money, super.key});

  final Report report;
  final ReportMoney money;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final span = r.period.span;
    // A salary would flatten the days around it: they show only spending.
    final both = span == ReportSpan.year || span == ReportSpan.quarter;
    final colors = [if (both) OrdoColors.income, OrdoColors.accent];

    String axisLabel(int i, ReportBucket b) => switch (span) {
      ReportSpan.year => toBeginningOfSentenceCase(
        DateFormat('MMM', 'es').format(b.name),
      ),
      ReportSpan.quarter => i.isEven ? shortDay(b.from) : '',
      ReportSpan.month =>
        const {1, 8, 15, 22}.contains(b.from.day) || i == r.buckets.length - 1
            ? '${b.from.day}'
            : '',
      ReportSpan.week => weekdayShort[i],
    };

    String detail(ReportBucket b) {
      final name = bucketName(b, span);
      return switch (b.coverage) {
        Coverage.none => '$name: sin datos',
        Coverage.future when b.expense.isZero => '$name: por venir',
        Coverage.future => '$name: ${money(b.expense)} en cuotas por venir',
        _ when !both =>
          b.expense.isZero
              ? '$name: sin gastos'
              : '$name: gastaste ${money(b.expense)}',
        _ =>
          '$name: ingresó ${money(b.income)}, gastaste ${money(b.expense)}'
              '${b.coverage == Coverage.partial ? ' (incompleto)' : ''}',
      };
    }

    int? initial;
    for (final (i, b) in r.buckets.indexed) {
      if (b.coverage == Coverage.none || b.coverage == Coverage.future) {
        continue;
      }
      if (both ||
          initial == null ||
          b.expense.compareTo(r.buckets[initial].expense) > 0) {
        initial = i;
      }
    }
    return ReportCard(
      key: const Key('report.trend'),
      title: switch (span) {
        ReportSpan.year => 'Mes a mes',
        ReportSpan.quarter => 'Semana a semana',
        _ => 'Gasto por día',
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (both) ...[
            Wrap(
              spacing: OrdoSpace.sm,
              children: [
                _Key(OrdoColors.income, 'Ingresó'),
                _Key(OrdoColors.accent, 'Gastaste'),
              ],
            ),
            const SizedBox(height: OrdoSpace.xs),
          ],
          ReportBars(
            slots: [
              for (final (i, b) in r.buckets.indexed)
                BarSlot(
                  values: [
                    if (both) b.income.minorUnits,
                    b.expense.minorUnits,
                  ],
                  axisLabel: axisLabel(i, b),
                  detail: detail(b),
                  known: b.coverage != Coverage.none,
                ),
            ],
            colors: colors,
            axis: (m) => money.axis(m, r.currency),
            initial: initial,
            semanticLabel: initial == null
                ? 'Gráfica sin datos'
                : 'Gráfica de ${both ? 'ingresos y gastos' : 'gastos'}. '
                      '${detail(r.buckets[initial])}',
          ),
        ],
      ),
    );
  }
}

/// What stands out in the period.
class FindingsCard extends StatelessWidget {
  const FindingsCard({required this.report, required this.money, super.key});

  final Report report;
  final ReportMoney money;

  static const _most = 5;

  static IconData _icon(FindingKind k) => switch (k) {
    FindingKind.incomeJustBefore => Icons.event_available_outlined,
    FindingKind.weekday => Icons.calendar_today_outlined,
    FindingKind.topCategory => Icons.pie_chart_outline,
    FindingKind.categoryUp => Icons.trending_up,
    FindingKind.frequentMerchant => Icons.repeat,
    FindingKind.smallPurchases => Icons.grain,
    FindingKind.fewLargePurchases => Icons.stacked_bar_chart,
    FindingKind.lentMoreThanSpent => Icons.handshake_outlined,
    FindingKind.uncategorized => Icons.label_off_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final findings = report.findings.take(_most);
    return ReportCard(
      key: const Key('report.findings'),
      title: 'Tu patrón',
      child: findings.isEmpty
          ? const StateView.empty(
              icon: Icons.insights_outlined,
              title: 'Aún no hay un patrón claro',
              detail: 'Aparece aquí cuando haya más movimientos.',
            )
          : RowGroup(
              children: [
                for (final f in findings)
                  () {
                    final (title, detail) = findingText(
                      f,
                      money,
                      report.period.span,
                    );
                    return ListRow(
                      leading: IconTile(_icon(f.kind)),
                      title: title,
                      subtitle: detail,
                    );
                  }(),
              ],
            ),
    );
  }
}

/// Running total against the previous period.
class PaceCard extends StatelessWidget {
  const PaceCard({required this.report, required this.money, super.key});

  final Report report;
  final ReportMoney money;

  static List<int> _running(Iterable<int> daily) {
    var sum = 0;
    return [for (final v in daily) sum += v];
  }

  @override
  Widget build(BuildContext context) {
    final r = report;
    final c = r.comparison!;
    final now = _running(
      r.dailyExpense.take(r.isRunning ? r.coveredDays : r.period.days),
    );
    final before = _running(c.dailyExpense);
    Money at(List<int> v, int day) =>
        Money(v[math.min(day, v.length - 1)], r.currency);
    String detail(int day) =>
        'Día ${day + 1}: ${day < now.length ? '${money(at(now, day))}, ' : ''}'
        'antes ${money(at(before, day))}';
    return ReportCard(
      key: const Key('report.pace'),
      title: 'A qué ritmo gastas',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: OrdoSpace.sm,
            children: [
              _Key(OrdoColors.accent, periodLabel(r.period)),
              _Key(OrdoColors.textFaint, periodLabel(c.period)),
            ],
          ),
          const SizedBox(height: OrdoSpace.xs),
          PaceChart(
            current: now,
            previous: before,
            days: math.max(r.period.days, c.period.days),
            detail: detail,
            axis: (m) => money.axis(m, r.currency),
            semanticLabel:
                'Gasto acumulado contra ${previousName(r.period.span)}. '
                '${detail(math.max(0, now.length - 1))}',
          ),
        ],
      ),
    );
  }
}

/// How much of the spending was already decided.
class NatureCard extends StatelessWidget {
  const NatureCard({required this.report, required this.money, super.key});

  final Report report;
  final ReportMoney money;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final parts = [
      (SpendNature.fixed, 'Pagos fijos', OrdoColors.accent),
      (SpendNature.installment, 'Cuotas', OrdoColors.peach),
      (SpendNature.variable, 'Del día a día', OrdoColors.sky),
    ];
    final theme = Theme.of(context).textTheme;
    return ReportCard(
      key: const Key('report.nature'),
      title: 'Fijo o del día a día',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          ExcludeSemantics(
            child: Row(
              children: [
                for (final (n, _, color) in parts)
                  if (!r.byNature[n]!.isZero)
                    Expanded(
                      flex: math.max(1, r.natureSharePct(n) ?? 0),
                      child: Container(
                        height: 12,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: OrdoSpace.xs),
          for (final (n, label, color) in parts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(child: _Key(color, label)),
                  Text(
                    '${r.natureSharePct(n) ?? 0}%',
                    style: theme.bodySmall,
                  ),
                  const SizedBox(width: 12),
                  Text(money(r.byNature[n]!), style: theme.titleSmall),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

enum _By {
  category('Categoría'),
  merchant('Comercio'),
  account('Cuenta');

  const _By(this.label);

  final String label;
}

/// Ranked spending; a merchant opens its movements.
class WhereCard extends ConsumerStatefulWidget {
  const WhereCard({required this.report, required this.money, super.key});

  final Report report;
  final ReportMoney money;

  @override
  ConsumerState<WhereCard> createState() => _WhereCardState();
}

class _WhereCardState extends ConsumerState<WhereCard> {
  static const _few = 7;

  _By _by = _By.category;
  bool _all = false;

  void _open(ReportSlice s) {
    final p = widget.report.period;
    ref
        .read(movementRangeProvider.notifier)
        .custom(
          DateTimeRange(
            start: p.from,
            end: DateTime(p.to.year, p.to.month, p.to.day - 1),
          ),
        );
    ref.read(movementFilterProvider.notifier)
      ..reset()
      ..update(
        (f) => _by == _By.category
            ? f.copyWith(
                categoryId: () => s.id,
                direction: () => TransactionDirection.expense,
              )
            : f.copyWith(query: s.label),
      );
    context.go(AppRoutes.movements);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final slices = switch (_by) {
      _By.category => r.categories,
      _By.merchant => r.merchants,
      _By.account => r.accounts,
    };
    final top = slices.isEmpty ? 1 : slices.first.total.minorUnits;
    return ReportCard(
      key: const Key('report.where'),
      title: 'Dónde gastas',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          SegmentedTabs<_By>(
            options: [for (final b in _By.values) (b, b.label)],
            selected: _by,
            onSelected: (b) => setState(() {
              _by = b;
              _all = false;
            }),
          ),
          const SizedBox(height: OrdoSpace.xs),
          if (slices.isEmpty) const StateView.empty(title: 'Sin gastos'),
          for (final s in _all ? slices : slices.take(_few))
            () {
              final pct = percentOf(s.total.minorUnits, r.expense.minorUnits);
              final change = s.changePct;
              final row = SpendRow(
                label: _by == _By.merchant ? readableName(s.label) : s.label,
                amount: widget.money(s.total),
                detail: [
                  if (_by != _By.merchant)
                    '${pct ?? 0}%'
                  else if (s.count > 1)
                    '${s.count} veces',
                  if (change != null && change != 0)
                    '${change.abs()}% ${change > 0 ? 'más' : 'menos'}',
                ].join(' · '),
                share: top <= 0 ? 0 : s.total.minorUnits / top,
              );
              return _by == _By.category ||
                      _by == _By.merchant && s.label != 'Sin nombre'
                  ? InkWell(
                      borderRadius: BorderRadius.circular(OrdoRadius.sm),
                      onTap: () => _open(s),
                      child: row,
                    )
                  : row;
            }(),
          if (slices.length > _few)
            Align(
              child: TextButton(
                onPressed: () => setState(() => _all = !_all),
                child: Text(_all ? 'Ver menos' : 'Ver los ${slices.length}'),
              ),
            ),
        ],
      ),
    );
  }
}

/// Average spending of each day of the week.
class WeekdayCard extends StatelessWidget {
  const WeekdayCard({required this.report, required this.money, super.key});

  final Report report;
  final ReportMoney money;

  @override
  Widget build(BuildContext context) {
    final days = report.weekdays;
    if (days == null) {
      return ReportCard(
        key: const Key('report.weekdays'),
        title: 'Qué días gastas',
        child: StateView.empty(
          icon: Icons.calendar_today_outlined,
          title: 'Faltan días para compararlos',
          detail:
              'Hacen falta $minDaysForWeekdays y hay ${report.coveredDays}.',
        ),
      );
    }
    var top = 0;
    for (var i = 1; i < 7; i++) {
      if (days[i].compareTo(days[top]) > 0) top = i;
    }
    String detail(int i) =>
        '${toBeginningOfSentenceCase(weekdayShort[i])}: ${money(days[i])} '
        'en promedio';
    return ReportCard(
      key: const Key('report.weekdays'),
      title: 'Qué días gastas',
      note: 'Sin pagos fijos ni cuotas',
      child: ReportBars(
        height: 130,
        colors: [OrdoColors.accent],
        slots: [
          for (final (i, m) in days.indexed)
            BarSlot(
              values: [m.minorUnits],
              axisLabel: weekdayShort[i],
              detail: detail(i),
            ),
        ],
        axis: (m) => money.axis(m, report.currency),
        initial: days[top].isZero ? null : top,
        semanticLabel:
            'Gasto promedio por día de la semana. El más alto, ${detail(top)}',
      ),
    );
  }
}

/// How much goes in small purchases and how much in large ones.
class SizesCard extends StatelessWidget {
  const SizesCard({required this.report, required this.money, super.key});

  final Report report;
  final ReportMoney money;

  static String _short(Money m) {
    final units = m.minorUnits ~/ m.currency.factor;
    final text = NumberFormat.decimalPattern('es_419').format(units);
    return '${m.currency.symbol}$text';
  }

  @override
  Widget build(BuildContext context) {
    final top = report.sizes.fold(
      1,
      (m, b) => math.max(m, b.total.minorUnits),
    );
    return ReportCard(
      key: const Key('report.sizes'),
      title: 'Tamaño de tus compras',
      note: 'Sin pagos fijos ni cuotas',
      child: Column(
        children: [
          for (final (i, b) in report.sizes.indexed)
            SpendRow(
              label: i == 0
                  ? 'Menos de ${_short(b.max!)}'
                  : b.max == null
                  ? '${_short(b.min)} o más'
                  : '${_short(b.min)} a ${_short(b.max!)}',
              detail: plural(b.count, 'compra', 'compras'),
              amount: money(b.total),
              share: b.total.minorUnits / top,
            ),
        ],
      ),
    );
  }
}

/// Spending of every day of a quarter or a year.
class HeatmapCard extends StatelessWidget {
  const HeatmapCard({required this.report, required this.money, super.key});

  final Report report;
  final ReportMoney money;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final since = r.trackedSince;
    int? value(DateTime d) =>
        since == null ||
            d.isBefore(since) ||
            d.isAfter(r.today) ||
            !r.period.contains(d)
        ? null
        : r.dailyExpense[daysBetween(r.period.from, d)];
    final months = [
      for (final m in r.period.calendarMonths)
        if (since != null &&
            !m.isAfter(r.today) &&
            DateTime(m.year, m.month + 1).isAfter(since))
          m,
    ];
    // Four tones with as many days each.
    final spent = r.dailyExpense.where((v) => v > 0).toList()..sort();
    final steps = [
      if (spent.isNotEmpty)
        for (final q in [1, 2, 3]) spent[spent.length * q ~/ 4],
    ];
    return ReportCard(
      key: const Key('report.heatmap'),
      title: 'Tus días',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DayHeatmap(
            rows: [
              for (final m in months)
                HeatRow(DateFormat('MMM', 'es').format(m), [
                  for (var d = 1; d <= dayIn31(m); d++)
                    value(DateTime(m.year, m.month, d)),
                ]),
            ],
            steps: steps,
            detail: (row, day) {
              final d = DateTime(months[row].year, months[row].month, day + 1);
              final v = value(d);
              final name = toBeginningOfSentenceCase(
                DateFormat("EEEE d 'de' MMM", 'es').format(d),
              );
              return v == null
                  ? '$name: sin datos'
                  : v == 0
                  ? '$name: sin gastos'
                  : '$name: ${money(Money(v, r.currency))}';
            },
            semanticLabel:
                'Calendario de gasto. ${r.noSpendDays} días sin gastar de '
                '${r.coveredDays}.',
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: OrdoSpace.sm,
            runSpacing: 6,
            children: [
              Text(
                [
                  '${plural(r.noSpendDays, 'día', 'días')} sin gastar',
                  if (r.longestNoSpend > 1) '${r.longestNoSpend} seguidos',
                ].join(', '),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('menos', style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(width: 6),
                  for (var i = 0; i <= 4; i++)
                    Container(
                      width: 12,
                      height: 12,
                      margin: const EdgeInsets.all(1),
                      decoration: BoxDecoration(
                        color: DayHeatmap.tone(i, 4),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  const SizedBox(width: 6),
                  Text('más', style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  static int dayIn31(DateTime m) => DateTime(m.year, m.month + 1, 0).day;
}

/// The months with records, one per row; each opens its own report.
class MonthsCard extends ConsumerWidget {
  const MonthsCard({required this.report, required this.money, super.key});

  final Report report;
  final ReportMoney money;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final small = Theme.of(context).textTheme.bodySmall;
    final months = [
      for (final m in report.months.reversed)
        if (m.coverage == Coverage.full || m.coverage == Coverage.partial) m,
    ];
    Widget amount(String text, {Color? color, bool header = false}) => Expanded(
      flex: 4,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Text(
          text,
          style: header
              ? small
              : sora(13, FontWeight.w600).copyWith(
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
        ),
      ),
    );
    Widget line(List<Widget> cells) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          for (final (i, c) in cells.indexed) ...[
            if (i > 0) const SizedBox(width: 10),
            c,
          ],
        ],
      ),
    );
    return ReportCard(
      key: const Key('report.months'),
      title: 'Tus meses',
      child: RowGroup(
        children: [
          line([
            Expanded(flex: 4, child: Text('Mes', style: small)),
            amount('Ingresó', header: true),
            amount('Gastaste', header: true),
            amount('Balance', header: true),
          ]),
          for (final m in months)
            InkWell(
              onTap: () =>
                  ref.read(reportPeriodProvider.notifier).month(m.name),
              child: line([
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          bucketName(m, ReportSpan.year),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          m.coverage == Coverage.partial
                              ? 'incompleto'
                              : m.savingsRatePct == null
                              ? 'sin ingresos'
                              : 'ahorro ${m.savingsRatePct}%',
                          style: small,
                        ),
                      ),
                    ],
                  ),
                ),
                amount(money(m.income)),
                amount(money(m.expense)),
                amount(
                  money(m.net),
                  color: m.net.isNegative
                      ? OrdoColors.expense
                      : OrdoColors.income,
                ),
              ]),
            ),
        ],
      ),
    );
  }
}

/// The largest purchases; each opens its movement.
class LargestCard extends StatelessWidget {
  const LargestCard({required this.report, required this.money, super.key});

  final Report report;
  final ReportMoney money;

  @override
  Widget build(BuildContext context) => ReportCard(
    key: const Key('report.largest'),
    title: 'Tus gastos más grandes',
    child: RowGroup(
      children: [
        for (final Transaction t in report.largest)
          ListRow(
            leading: TransactionIcon(tx: t),
            title: transactionTitle(t),
            subtitle: shortDay(t.occurredAt.toLocal()),
            trailing: Text(
              money(t.amount),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            onTap: () => unawaited(showAddTransactionSheet(context, edit: t)),
          ),
      ],
    ),
  );
}

/// Where the income comes from.
class IncomeCard extends StatelessWidget {
  const IncomeCard({required this.report, required this.money, super.key});

  final Report report;
  final ReportMoney money;

  @override
  Widget build(BuildContext context) => ReportCard(
    key: const Key('report.income'),
    title: 'De dónde viene tu dinero',
    child: Column(
      children: [
        for (final s in report.incomeSources.take(6))
          SpendRow(
            label: s.label == 'Sin nombre'
                ? 'Ingreso sin nombre'
                : readableName(s.label),
            amount: money(s.total),
            detail:
                '${percentOf(s.total.minorUnits, report.income.minorUnits)}%',
            share: s.total.minorUnits / report.income.minorUnits,
            color: OrdoColors.income,
          ),
      ],
    ),
  );
}

/// Money that moved without being income or spending.
class OtherFlowsCard extends StatelessWidget {
  const OtherFlowsCard({required this.report, required this.money, super.key});

  final Report report;
  final ReportMoney money;

  @override
  Widget build(BuildContext context) {
    final o = report.other;
    Widget row(IconData icon, String title, Money m) => ListRow(
      leading: IconTile(icon),
      title: title,
      trailing: Text(money(m), style: Theme.of(context).textTheme.titleSmall),
    );
    return ReportCard(
      key: const Key('report.other'),
      title: 'Ahorro, tarjeta y préstamos',
      note: 'Dinero que se movió sin ser gasto',
      child: RowGroup(
        children: [
          if (!o.saved.isZero)
            row(Icons.savings_outlined, 'Metiste al ahorro', o.saved),
          if (!o.withdrawn.isZero)
            row(Icons.output, 'Sacaste del ahorro', o.withdrawn),
          if (!o.cardPaid.isZero)
            row(Icons.credit_card, 'Pagaste a la tarjeta', o.cardPaid),
          if (!o.lent.isZero)
            row(Icons.handshake_outlined, 'Prestaste', o.lent),
          if (!o.repaid.isZero) row(Icons.undo, 'Te devolvieron', o.repaid),
        ],
      ),
    );
  }
}
