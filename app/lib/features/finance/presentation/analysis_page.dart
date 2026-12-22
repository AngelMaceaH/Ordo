import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/app/ui/stat_tile.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_insights.dart';
import 'package:ordo/features/finance/presentation/daily_bars.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/month_switcher.dart';
import 'package:ordo/features/finance/presentation/spend_row.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// Views of the "Movimientos" section.
const List<(String, String)> movementTabs = [
  (AppRoutes.movements, 'Lista'),
  (AppRoutes.analysis, 'Análisis'),
];

String _money(Money m) => m.format(locale: 'es_419');

/// The month in detail: spending per day, pace, and where the money goes.
class AnalysisPage extends ConsumerWidget {
  const AnalysisPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final insights = ref.watch(monthInsightsProvider);
    final month = ref.watch(shownMonthProvider);
    return ShellPage(
      title: 'Movimientos',
      tabs: movementTabs,
      current: AppRoutes.analysis,
      children: [
        const MonthSwitcher(),
        const SizedBox(height: OrdoSpace.sm),
        if (ref.watch(monthTransactionsProvider).hasError)
          StateView.error(
            title: 'No se pudo cargar el análisis',
            onRetry: () => ref.invalidate(activeMonthsProvider),
          )
        else if (insights == null)
          const SkeletonList()
        else ...[
          _Figures(insights: insights, month: month),
          const SizedBox(height: OrdoSpace.sm),
          ResponsiveColumns(
            minWidth: 420,
            items: [
              GlassCard(
                key: const Key('analysis.daily'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const CardHeader('Gasto por día'),
                    const SizedBox(height: 4),
                    DailyBars(insights: insights, month: month, height: 150),
                  ],
                ),
              ),
              _WhereItGoes(insights: insights),
            ],
          ),
        ],
      ],
    );
  }
}

class _Figures extends StatelessWidget {
  const _Figures({required this.insights, required this.month});

  final MonthInsights insights;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final i = insights;
    final net = i.net;
    final rate = i.savingsRatePct;
    final change = i.expenseChangePct;
    final closed = i.daysElapsed >= i.daysInMonth;
    return KpiGrid(
      tiles: [
        StatTile(
          key: const Key('kpi.balance'),
          label: 'Balance',
          value: net.minorUnits < 0 ? '-${_money(-net)}' : '+${_money(net)}',
          valueColor: net.minorUnits < 0
              ? OrdoColors.expense
              : OrdoColors.income,
          caption: 'ingresos menos gastos',
        ),
        StatTile(
          key: const Key('kpi.savings'),
          label: 'Ahorro',
          value: rate == null ? '—' : '$rate%',
          caption: rate == null ? 'aún sin ingresos' : 'de tus ingresos',
        ),
        StatTile(
          key: const Key('kpi.daily'),
          label: 'Promedio diario',
          value: _money(i.dailyAverage),
          caption: i.daysElapsed == 0
              ? 'el mes no ha empezado'
              : 'en ${i.daysElapsed} '
                    '${i.daysElapsed == 1 ? 'día' : 'días'}',
        ),
        StatTile(
          key: const Key('kpi.projection'),
          label: closed ? 'Gasto total' : 'Proyección al ${i.daysInMonth}',
          value: _money(i.projectedExpense),
          captionColor: change != null && change > 0
              ? OrdoColors.expense
              : null,
          caption: change == null
              ? (closed ? 'mes cerrado' : 'al ritmo actual')
              : '${change.abs()}% ${change > 0 ? 'más' : 'menos'} que el mes '
                    'anterior',
        ),
      ],
    );
  }
}

enum _By {
  merchant('Comercio'),
  category('Categoría'),
  account('Cuenta');

  const _By(this.label);

  final String label;
}

/// Ranked spending by merchant, category or account.
class _WhereItGoes extends ConsumerStatefulWidget {
  const _WhereItGoes({required this.insights});

  final MonthInsights insights;

  @override
  ConsumerState<_WhereItGoes> createState() => _WhereItGoesState();
}

class _WhereItGoesState extends ConsumerState<_WhereItGoes> {
  _By _by = _By.merchant;

  List<SpendBucket> _categories() {
    final currency = widget.insights.currency;
    final txs =
        ref.watch(monthTransactionsProvider).value ?? const <Transaction>[];
    final names = {
      for (final c in ref.watch(categoriesProvider).value ?? const <Category>[])
        c.id: c.name,
    };
    final counts = <String?, int>{};
    final totals = <String?, int>{};
    for (final t in txs) {
      if (!isCountedSpend(t) || t.amount.currency != currency) continue;
      final id = names.containsKey(t.categoryId) ? t.categoryId : null;
      counts[id] = (counts[id] ?? 0) + 1;
      totals[id] = (totals[id] ?? 0) + t.amount.minorUnits;
    }
    return [
      for (final e in totals.entries)
        SpendBucket(
          names[e.key] ?? 'Sin categoría',
          Money(e.value, currency),
          counts[e.key]!,
        ),
    ]..sort((a, b) => b.total.minorUnits.compareTo(a.total.minorUnits));
  }

  @override
  Widget build(BuildContext context) {
    final buckets = switch (_by) {
      _By.merchant => widget.insights.topMerchants,
      _By.category => _categories(),
      _By.account => widget.insights.byAccount,
    };
    final top = buckets.isEmpty ? 1 : buckets.first.total.minorUnits;
    return GlassCard(
      key: const Key('analysis.where'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader('Dónde gastas'),
          const SizedBox(height: 12),
          SegmentedTabs<_By>(
            options: [for (final b in _By.values) (b, b.label)],
            selected: _by,
            onSelected: (b) => setState(() => _by = b),
          ),
          const SizedBox(height: 8),
          if (buckets.isEmpty)
            const StateView.empty(title: 'Sin gastos este mes'),
          for (final b in buckets)
            SpendRow(
              label: _by == _By.merchant ? readableName(b.label) : b.label,
              amount: _money(b.total),
              detail: b.count > 1 ? '${b.count} veces' : null,
              share: top <= 0 ? 0 : b.total.minorUnits / top,
            ),
        ],
      ),
    );
  }
}
