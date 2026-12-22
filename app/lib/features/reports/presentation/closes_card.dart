import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/planning/domain/month_close.dart';
import 'package:ordo/features/planning/presentation/month_close_text.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/planning/presentation/star_rating.dart';
import 'package:ordo/features/reports/domain/report.dart';
import 'package:ordo/features/reports/presentation/report_cards.dart';
import 'package:ordo/features/reports/presentation/report_text.dart';

/// How each month of the year closed, with its rating; each opens its close.
class ClosesCard extends ConsumerWidget {
  const ClosesCard({required this.report, required this.money, super.key});

  final Report report;
  final ReportMoney money;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final small = Theme.of(context).textTheme.bodySmall;
    final year = report.period.name.year;
    final closes = [
      for (final c in ref.watch(monthClosesProvider))
        if (c.period.month.year == year) c,
    ];
    final rated = [
      for (final c in closes)
        if (!c.running) ?c.stars,
    ];
    final tenths = rated.isEmpty
        ? null
        : divRound(rated.fold(0, (a, b) => a + b) * 10, rated.length);

    Widget cell(String text, {Color? color, bool header = false}) => Expanded(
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
      child: Row(spacing: 10, children: cells),
    );
    Widget row(MonthClose c) => InkWell(
      key: Key('report.close.${c.period.month.month}'),
      onTap: () {
        ref.read(shownCloseProvider.notifier).show(c.period.month);
        context.go(AppRoutes.monthClose);
      },
      child: line([
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  toBeginningOfSentenceCase(closeMonthName(c.period.month)),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (c.running)
                Text('en curso', style: small)
              else if (c.stars case final stars?)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: StarRating(stars, size: 14),
                )
              else
                Text('sin ingresos', style: small),
            ],
          ),
        ),
        cell(money(c.income)),
        cell(money(c.expense)),
        cell(
          money(c.saved),
          color: c.saved.isNegative ? OrdoColors.expense : OrdoColors.income,
        ),
      ]),
    );

    return ReportCard(
      key: const Key('report.closes'),
      title: 'Historial de cierres',
      note: tenths == null
          ? 'Cada mes se cierra al registrar el siguiente salario'
          : '${plural(rated.length, 'mes calificado', 'meses calificados')}, '
                '${tenths ~/ 10}.${tenths % 10} estrellas en promedio',
      child: closes.isEmpty
          ? const StateView.empty(title: 'Sin meses registrados')
          : RowGroup(
              children: [
                line([
                  Expanded(flex: 5, child: Text('Mes', style: small)),
                  cell('Ingresó', header: true),
                  cell('Gastaste', header: true),
                  cell('Guardaste', header: true),
                ]),
                for (final c in closes) row(c),
              ],
            ),
    );
  }
}
