import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/stat_tile.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

String _money(Money m) => m.format(locale: 'es_419');

/// Last month in one screen: what came in and went out, what was saved,
/// where the money went, who paid back, and the XP and challenges earned.
class MonthClosePage extends ConsumerStatefulWidget {
  const MonthClosePage({super.key});

  @override
  ConsumerState<MonthClosePage> createState() => _MonthClosePageState();
}

class _MonthClosePageState extends ConsumerState<MonthClosePage> {
  Map<String, int>? _xp;
  final Map<Challenge, bool> _monthly = {};

  DateTime get _month {
    final now = DateTime.now();
    return DateTime(now.year, now.month - 1);
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final repo = ref.read(planningRepositoryProvider);
    final m = _month;
    try {
      for (final c in Challenge.values.where((c) => !c.weekly)) {
        final met = await repo.claimChallenge(c.code, m);
        if (mounted) setState(() => _monthly[c] = met);
      }
      // After the claims, so their XP is counted.
      final xp = await repo.xpEarned(m, DateTime(m.year, m.month + 1));
      if (mounted) setState(() => _xp = xp);
    } on Exception {
      // Offline: the screen shows what it has locally.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final month = _month;
    final txs = ref.watch(lastMonthMovementsProvider).value ?? const [];
    final categories = {
      for (final c in ref.watch(categoriesProvider).value ?? const <Category>[])
        c.id: c,
    };
    final totals =
        summarize(txs)[Currency.hnl] ?? CurrencyTotals.zero(Currency.hnl);
    final income = totals.income.minorUnits;
    final expense = totals.expense.minorUnits;
    final saved = income - expense;
    final rate = income <= 0 ? null : saved * 100 ~/ income;
    final byCategory = spendByCategory(txs, Currency.hnl).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final biggest = [
      for (final t in txs)
        if (isCountedSpend(t) && t.amount.currency == Currency.hnl) t,
    ]..sort((a, b) => b.amount.minorUnits.compareTo(a.amount.minorUnits));
    final repaid = <String, int>{};
    for (final t in txs) {
      if (t.loan == LoanRole.repaid && t.amount.currency == Currency.hnl) {
        final who = t.counterparty ?? '';
        repaid[who] = (repaid[who] ?? 0) + t.amount.minorUnits;
      }
    }
    final xpTotal = _xp?.values.fold(0, (a, b) => a + b);
    final name = DateFormat.MMMM('es').format(month);

    return ShellPage(
      title: 'Cierre de $name',
      subtitle: rate == null
          ? 'Así terminó tu mes.'
          : rate >= 20
          ? '¡Mes excelente! Ahorraste el $rate % de lo que ganaste.'
          : rate >= 10
          ? 'Buen mes: ahorraste el $rate %.'
          : rate >= 0
          ? 'Cerraste en positivo. El reto es llegar al 10 %.'
          : 'Gastaste más de lo que entró. Este mes lo volteamos.',
      children: [
        LayoutBuilder(
          builder: (_, c) {
            final perRow = c.maxWidth >= 900 ? 4 : 2;
            const gap = 16.0;
            final w = (c.maxWidth - gap * (perRow - 1)) / perRow;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final t in [
                  StatTile(
                    icon: Icons.south_west,
                    color: OrdoColors.income,
                    label: 'Ingresos',
                    value: _money(totals.income),
                    caption: 'sin préstamos ni transferencias',
                  ),
                  StatTile(
                    icon: Icons.north_east,
                    color: OrdoColors.expense,
                    label: 'Gastos',
                    value: _money(totals.expense),
                    caption: 'incluye cuotas del mes',
                  ),
                  StatTile(
                    icon: Icons.savings_outlined,
                    color: saved >= 0 ? OrdoColors.mint : OrdoColors.expense,
                    label: 'Ahorro',
                    value: _money(Money(saved, Currency.hnl)),
                    caption: rate == null
                        ? 'sin ingresos'
                        : '$rate % de tus ingresos',
                  ),
                  StatTile(
                    icon: Icons.bolt,
                    color: OrdoColors.warning,
                    label: 'XP ganado',
                    value: xpTotal == null ? '—' : '+$xpTotal',
                    caption: xpTotal == null ? 'Sin conexión' : 'en el mes',
                  ),
                ])
                  SizedBox(width: w, child: t),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        ResponsiveColumns(
          items: [
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CardHeader(
                    'En qué se fue',
                    icon: Icons.pie_chart_outline,
                  ),
                  const SizedBox(height: 8),
                  if (byCategory.isEmpty)
                    Text('Sin gastos.', style: theme.textTheme.bodySmall),
                  for (final e in byCategory.take(6))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Icon(
                            categoryIcon(categories[e.key]?.icon ?? 'tag'),
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              categories[e.key]?.name ?? 'Sin categoría',
                            ),
                          ),
                          Text(
                            '${_money(Money(e.value, Currency.hnl))} · '
                            '${expense == 0 ? 0 : e.value * 100 ~/ expense} %',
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
                    icon: Icons.emoji_events_outlined,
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
                  if (biggest.isNotEmpty) ...[
                    const Divider(height: 24),
                    Text('Gasto más grande', style: theme.textTheme.bodySmall),
                    Text(
                      '${biggest.first.merchant ?? 'Sin nombre'} · '
                      '${_money(biggest.first.amount)}',
                      style: sora(14, FontWeight.w600),
                    ),
                  ],
                  if (repaid.isNotEmpty) ...[
                    const Divider(height: 24),
                    Text('Te pagaron', style: theme.textTheme.bodySmall),
                    for (final e in repaid.entries)
                      Text(
                        '${e.key}: ${_money(Money(e.value, Currency.hnl))}',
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
