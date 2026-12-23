import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/shell.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/movements_page.dart';
import 'package:ordo/features/reports/domain/report.dart';
import 'package:ordo/features/reports/domain/report_period.dart';
import 'package:ordo/features/reports/presentation/closes_card.dart';
import 'package:ordo/features/reports/presentation/report_cards.dart';
import 'package:ordo/features/reports/presentation/report_providers.dart';
import 'package:ordo/features/reports/presentation/report_text.dart';

/// Opens the report of the month shown on the home page.
void openMonthReport(BuildContext context, WidgetRef ref) {
  ref.read(reportPeriodProvider.notifier).month(ref.read(shownMonthProvider));
  context.go(AppRoutes.reports);
}

/// Habits over a week, a month, a quarter or a year.
class ReportsPage extends ConsumerWidget {
  const ReportsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(reportProvider);
    final money = ReportMoney(hidden: ref.watch(hideAmountsProvider));
    // Phones reach it from Movimientos; bigger screens, from the side bar.
    final phone = MediaQuery.sizeOf(context).width < wideLayout;
    return ShellPage(
      title: phone ? 'Movimientos' : 'Reportes',
      amounts: true,
      tabs: phone ? movementTabs : null,
      current: AppRoutes.reports,
      children: [
        _PeriodBar(since: report.value?.trackedSince),
        const SizedBox(height: OrdoSpace.sm),
        ...report.when(
          loading: () => const [SkeletonList(rows: 8)],
          error: (_, _) => [
            StateView.error(
              title: 'No se pudo cargar el reporte',
              onRetry: () => ref.invalidate(reportMovementsProvider),
            ),
          ],
          data: (r) => r.isEmpty
              ? const [
                  StateView.empty(
                    icon: Icons.insights_outlined,
                    title: 'No hay movimientos en estas fechas',
                    detail:
                        'Cuando registres ingresos o gastos, aquí verás '
                        'tu patrón.',
                  ),
                ]
              : _content(r, money),
        ),
      ],
    );
  }

  static int _recorded(Report r) => r.months
      .where(
        (m) => m.coverage == Coverage.full || m.coverage == Coverage.partial,
      )
      .length;

  List<Widget> _content(Report r, ReportMoney money) {
    // Rough heights, so the columns end close to level.
    final cards = <(Widget, double)>[
      (
        WhereCard(report: r, money: money),
        150 + 52.0 * r.categories.length.clamp(1, 7),
      ),
      // The closes are kept in lempiras.
      if (r.period.span == ReportSpan.year && r.currency == Currency.hnl)
        (
          ClosesCard(report: r, money: money),
          110 + 58.0 * _recorded(r),
        )
      else if (r.months.isNotEmpty)
        (
          MonthsCard(report: r, money: money),
          110 + 58.0 * _recorded(r),
        ),
      (NatureCard(report: r, money: money), 200),
      if (r.months.isNotEmpty)
        (
          HeatmapCard(report: r, money: money),
          150 + 20.0 * _recorded(r),
        ),
      if (r.comparison != null) (PaceCard(report: r, money: money), 280),
      if (r.period.span != ReportSpan.week)
        (WeekdayCard(report: r, money: money), 270),
      (SizesCard(report: r, money: money), 350),
      if (r.largest.isNotEmpty)
        (
          LargestCard(report: r, money: money),
          70 + 63.0 * r.largest.length,
        ),
      if (r.incomeSources.isNotEmpty)
        (
          IncomeCard(report: r, money: money),
          70 + 46.0 * r.incomeSources.length.clamp(1, 6),
        ),
      if (!r.other.isEmpty) (OtherFlowsCard(report: r, money: money), 300),
    ];
    return [
      _Notice(report: r),
      ReportFigures(report: r, money: money),
      const SizedBox(height: OrdoSpace.sm),
      LayoutBuilder(
        builder: (_, c) {
          final trend = TrendCard(report: r, money: money);
          final findings = FindingsCard(report: r, money: money);
          return c.maxWidth < 900
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    findings,
                    const SizedBox(height: OrdoSpace.sm),
                    trend,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: trend),
                    const SizedBox(width: OrdoSpace.sm),
                    Expanded(flex: 2, child: findings),
                  ],
                );
        },
      ),
      const SizedBox(height: OrdoSpace.sm),
      ResponsiveColumns(
        minWidth: 400,
        maxColumns: 4,
        items: [for (final (w, _) in cards) w],
        weights: [for (final (_, h) in cards) h],
      ),
    ];
  }
}

/// Since when there are records and what is left out, only when it matters.
class _Notice extends StatelessWidget {
  const _Notice({required this.report});

  final Report report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final others = plural(r.otherCurrencyCount, 'movimiento', 'movimientos');
    final late =
        'Tus registros empiezan el ${shortDay(r.trackedSince ?? r.today)}: '
        'los promedios usan solo los días con datos.';
    final alone =
        'Todavía no hay ${_unit(r.period.span)} anterior completo '
        'para comparar.';
    final lines = [
      if (r.startsLate) late else if (r.comparison == null) alone,
      if (r.otherCurrencyCount > 0) 'No se suman $others en otra moneda.',
    ];
    if (lines.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: OrdoSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 16, color: OrdoColors.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              lines.join(' '),
              key: const Key('report.notice'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  static String _unit(ReportSpan s) => switch (s) {
    ReportSpan.week => 'un período',
    ReportSpan.month => 'un mes',
    ReportSpan.quarter => 'un trimestre',
    ReportSpan.year => 'un año',
  };
}

/// Span on one side, which one on the other.
class _PeriodBar extends ConsumerWidget {
  const _PeriodBar({required this.since});

  final DateTime? since;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(reportPeriodProvider);
    final notifier = ref.read(reportPeriodProvider.notifier);
    final hasOlder = since != null && since!.isBefore(period.from);
    final hasNewer = !period.to.isAfter(DateTime.now());
    final spans = SegmentedTabs<ReportSpan>(
      key: const Key('report.span'),
      options: [for (final s in ReportSpan.values) (s, s.label)],
      selected: period.span,
      onSelected: notifier.span,
    );
    final title = Text(
      periodLabel(period),
      key: const Key('report.period'),
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.titleMedium,
    );
    final older = IconButton(
      key: const Key('report.older'),
      tooltip: 'Anterior',
      onPressed: hasOlder ? notifier.older : null,
      icon: const Icon(Icons.chevron_left),
    );
    final newer = IconButton(
      key: const Key('report.newer'),
      tooltip: 'Siguiente',
      onPressed: hasNewer ? notifier.newer : null,
      icon: const Icon(Icons.chevron_right),
    );
    return LayoutBuilder(
      builder: (_, c) => c.maxWidth < wideLayout
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                spans,
                const SizedBox(height: 4),
                Row(
                  children: [
                    older,
                    Expanded(child: title),
                    newer,
                  ],
                ),
              ],
            )
          : Row(
              children: [
                Flexible(child: spans),
                const SizedBox(width: OrdoSpace.sm),
                older,
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 150),
                  child: title,
                ),
                newer,
              ],
            ),
    );
  }
}
