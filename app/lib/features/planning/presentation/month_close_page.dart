import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/stat_tile.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/domain/month_close.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/planning/presentation/month_close_celebration.dart';
import 'package:ordo/features/planning/presentation/month_close_text.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/planning/presentation/star_rating.dart';
import 'package:ordo/features/reports/presentation/report_providers.dart';

/// One month in one screen: its rating, what came in and went out, where
/// the money went, who paid back, and the XP and challenges earned. Opens on
/// the last closed month, or on the running one when none closed yet.
class MonthClosePage extends ConsumerStatefulWidget {
  const MonthClosePage({super.key});

  @override
  ConsumerState<MonthClosePage> createState() => _MonthClosePageState();
}

class _MonthClosePageState extends ConsumerState<MonthClosePage> {
  MonthClose? _loaded;
  Map<String, int>? _xp;
  final Map<Challenge, bool> _monthly = {};

  /// XP and challenges of [close]; once per month shown.
  void _load(MonthClose close) {
    if (_loaded?.period == close.period) return;
    _loaded = close;
    _xp = null;
    _monthly.clear();
    unawaited(_fetch(close));
  }

  /// The server checks the challenges by calendar months.
  static bool _challengesOver(MonthClose close) => !DateTime.now().isBefore(
    DateTime(close.period.month.year, close.period.month.month + 1),
  );

  Future<void> _fetch(MonthClose close) async {
    final repo = ref.read(planningRepositoryProvider);
    final period = close.period;
    bool current() => mounted && _loaded?.period == period;
    try {
      if (_challengesOver(close)) {
        for (final c in Challenge.values.where((c) => !c.weekly)) {
          final met = await repo.claimChallenge(c.code, period.month);
          if (current()) setState(() => _monthly[c] = met);
        }
      }
      // After the claims, so their XP is counted.
      final xp = await repo.xpEarned(period.from, period.to);
      if (current()) setState(() => _xp = xp);
    } on Exception {
      // Offline: the screen shows what it has locally.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final movements = ref.watch(allMovementsProvider);
    final closes = ref.watch(monthClosesProvider);
    if (closes.isEmpty) {
      return ShellPage(
        title: 'Cierre de mes',
        children: [
          if (movements.hasError)
            StateView.error(
              title: 'No se pudo cargar el cierre',
              onRetry: () => ref.invalidate(allMovementsProvider),
            )
          else if (!movements.hasValue)
            const SkeletonList(rows: 6)
          else
            const StateView.empty(
              icon: Icons.star_outline_rounded,
              title: 'Aún no hay meses que cerrar',
              detail:
                  'Cuando registres un salario empieza tu mes, y con el '
                  'siguiente se cierra con su calificación.',
            ),
        ],
      );
    }
    final picked = ref.watch(shownCloseProvider);
    final close =
        closes.where((c) => c.period.month == picked).firstOrNull ??
        closes.where((c) => !c.running).firstOrNull ??
        closes.first;
    _load(close);
    final hidden = ref.watch(hideAmountsProvider);
    String money(int minor) => masked(
      (minor < 0 ? '-' : '') +
          Money(minor.abs(), Currency.hnl).format(locale: 'es_419'),
      hidden: hidden,
    );
    final expense = close.expense.minorUnits;
    final spent = close.categories.where((c) => c.spent > 0);
    final xpTotal = _xp?.values.fold(0, (a, b) => a + b);
    final pct = close.savedPct;
    final name = closeMonthName(close.period.month);
    final i = closes.indexOf(close);
    void show(int at) =>
        ref.read(shownCloseProvider.notifier).show(closes[at].period.month);

    return ShellPage(
      title: close.running ? 'Así va $name' : 'Cierre de $name',
      subtitle: close.running
          ? '${closeDates(close.period)}. Se cierra cuando registres tu '
                'próximo salario.'
          : '${closeDates(close.period)}. ${closeVerdict(close)}',
      children: [
        GlassCard(
          tint: OrdoColors.accent,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: OrdoSpace.sm,
            runSpacing: 12,
            children: [
              if (close.stars case final stars?)
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    StarRating(stars, size: 30),
                    Text(
                      '${close.score} de 100',
                      key: const Key('close.score'),
                      style: theme.textTheme.titleSmall,
                    ),
                  ],
                )
              else
                Text(closeVerdict(close), style: theme.textTheme.titleSmall),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (closes.length > 1) ...[
                    IconButton(
                      key: const Key('close.older'),
                      tooltip: 'Mes anterior',
                      onPressed: i + 1 < closes.length
                          ? () => show(i + 1)
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    IconButton(
                      key: const Key('close.newer'),
                      tooltip: 'Mes siguiente',
                      onPressed: i > 0 ? () => show(i - 1) : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                  TextButton.icon(
                    key: const Key('close.play'),
                    onPressed: () => unawaited(
                      showMonthClose(context, close.period.month),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded, size: 20),
                    label: const Text('Ver animación'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        KpiGrid(
          tiles: [
            StatTile(
              label: 'Ingresos',
              value: money(close.income.minorUnits),
              caption: 'sin préstamos ni transferencias',
            ),
            StatTile(
              label: 'Gastos',
              value: money(expense),
              caption: 'incluye cuotas del mes',
            ),
            StatTile(
              label: 'Ahorro',
              value: money(close.saved.minorUnits),
              caption: pct == null ? 'sin ingresos' : '$pct % de tus ingresos',
            ),
            StatTile(
              label: 'XP ganado',
              value: xpTotal == null ? '—' : '+$xpTotal',
              caption: xpTotal == null ? 'Sin conexión' : 'en el mes',
            ),
          ],
        ),
        const SizedBox(height: 16),
        ResponsiveColumns(
          items: [
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CardHeader(
                    'Conclusiones',
                    trailing: TextButton(
                      key: const Key('close.report'),
                      onPressed: () {
                        ref
                            .read(reportPeriodProvider.notifier)
                            .month(close.period.month);
                        context.go(AppRoutes.reports);
                      },
                      child: const Text('Ver reporte'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final (icon, text) in closeConclusions(
                    close,
                    hidden: hidden,
                  ))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(icon, size: 18, color: OrdoColors.accent),
                          const SizedBox(width: 10),
                          Expanded(child: Text(text)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (close.stars != null)
              GlassCard(
                key: const Key('close.criteria'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CardHeader(
                      close.running
                          ? 'Calificación hasta hoy'
                          : 'Cómo se calificó',
                    ),
                    const SizedBox(height: 8),
                    for (final MapEntry(key: c, value: got)
                        in close.scores.entries)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text(closeCriterionName(c))),
                                Text(
                                  '$got de ${c.points}',
                                  style: theme.textTheme.titleSmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(
                                OrdoRadius.full,
                              ),
                              child: LinearProgressIndicator(
                                value: got / c.points,
                                minHeight: 6,
                                color: StarRating.gold,
                                backgroundColor: OrdoColors.glass,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              closeCriterionText(close, c),
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CardHeader(
                    'En qué se fue',
                  ),
                  const SizedBox(height: 8),
                  if (expense == 0)
                    Text('Sin gastos.', style: theme.textTheme.bodySmall),
                  for (final (icon, label, minor) in [
                    for (final c in spent.take(6))
                      (c.category.icon, c.category.name, c.spent),
                    if (close.uncategorized > 0)
                      ('tag', 'Sin categoría', close.uncategorized),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Icon(categoryIcon(icon), size: 18),
                          const SizedBox(width: 10),
                          Expanded(child: Text(label)),
                          Text(
                            '${money(minor)} · ${minor * 100 ~/ expense} %',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CardHeader(
                    'Retos del mes',
                  ),
                  if (!_challengesOver(close))
                    Text(
                      'Se revisan al terminar $name en el calendario.',
                      style: theme.textTheme.bodySmall,
                    ),
                  const SizedBox(height: 8),
                  for (final c in Challenge.values.where((c) => !c.weekly))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Icon(
                            switch (_monthly[c]) {
                              true => Icons.check_circle,
                              false => Icons.cancel_outlined,
                              null => Icons.hourglass_empty,
                            },
                            size: 20,
                            color: _monthly[c] ?? false
                                ? OrdoColors.mint
                                : OrdoColors.textFaint,
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text(c.title)),
                          Text(
                            '+${c.xp} XP',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  if (close.repaid.isNotEmpty) ...[
                    const Divider(height: 24),
                    Text('Te pagaron', style: theme.textTheme.bodySmall),
                    for (final e in close.repaid.entries)
                      Text(
                        '${e.key}: ${money(e.value)}',
                        style: sora(14, FontWeight.w600),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
