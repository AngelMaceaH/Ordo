import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/presentation/account_labels.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/spend_row.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';
import 'package:ordo/features/planning/domain/category_budget.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/planning/presentation/goals_page.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/reports/presentation/reports_page.dart';

/// Most rows in each card; the rest is in its section.
const _maxRows = 5;

String _money(Money m, {required bool hidden}) => masked(
  m.minorUnits < 0
      ? '-${(-m).format(locale: 'es_419')}'
      : m.format(locale: 'es_419'),
  hidden: hidden,
  symbol: m.currency.symbol,
);

/// A summary of each section, for screens with room: accounts, where the
/// money goes, budgets and goals.
class OverviewCards extends ConsumerWidget {
  const OverviewCards({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final merchants = ref.watch(monthInsightsProvider)?.topMerchants ?? [];
    return ResponsiveColumns(
      key: const Key('home.overview'),
      minWidth: 400,
      items: [
        if (accounts.isNotEmpty) _Accounts(accounts: accounts),
        if (merchants.isNotEmpty) const _Spending(),
        const _Budgets(),
        const _Goals(),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.title,
    required this.child,
    this.route,
    this.onMore,
    super.key,
  });

  final String title;
  final String? route;

  /// Instead of just opening [route].
  final VoidCallback? onMore;
  final Widget child;

  @override
  Widget build(BuildContext context) => GlassCard(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CardHeader(
          title,
          trailing: TextButton(
            onPressed: onMore ?? () => context.go(route!),
            child: const Text('Ver más'),
          ),
        ),
        child,
      ],
    ),
  );
}

class _Accounts extends ConsumerWidget {
  const _Accounts({required this.accounts});

  final List<Account> accounts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hideAmountsProvider);
    final balances = ref.watch(accountBalancesProvider);
    int size(Account a) => balances[a.id]?.minorUnits.abs() ?? 0;
    final top = [...accounts]..sort((a, b) => size(b).compareTo(size(a)));
    return _Card(
      key: const Key('home.accounts'),
      title: 'Tus cuentas',
      route: AppRoutes.accounts,
      child: RowGroup(
        children: [
          for (final a in top.take(_maxRows))
            ListRow(
              leading: IconTile(accountKindIcon(a.kind)),
              title: a.name,
              subtitle: a.institution ?? accountKindLabel(a.kind),
              trailing: Text(
                _money(balances[a.id] ?? Money(0, a.currency), hidden: hidden),
                style: sora(14, FontWeight.w600).copyWith(
                  color: (balances[a.id]?.minorUnits ?? 0) < 0
                      ? OrdoColors.expense
                      : null,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Spending extends ConsumerWidget {
  const _Spending();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hideAmountsProvider);
    final buckets = ref.watch(monthInsightsProvider)?.topMerchants ?? [];
    final top = buckets.isEmpty ? 0 : buckets.first.total.minorUnits;
    return _Card(
      key: const Key('home.spending'),
      title: 'Dónde gastas más',
      onMore: () => openMonthReport(context, ref),
      child: Column(
        children: [
          for (final b in buckets.take(_maxRows))
            SpendRow(
              label: readableName(b.label),
              amount: _money(b.total, hidden: hidden),
              detail: b.count > 1 ? '${b.count} veces' : null,
              share: top <= 0 ? 0 : b.total.minorUnits / top,
            ),
        ],
      ),
    );
  }
}

/// This month's budgets, the most used first.
class _Budgets extends ConsumerWidget {
  const _Budgets();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hideAmountsProvider);
    final limits = ref.watch(budgetLimitsProvider);
    final spend = spendByCategory(
      ref.watch(thisMonthMovementsProvider).value ?? const [],
      Currency.hnl,
    );
    double used(CategoryBudget b) => b.spent / b.limit!;
    final budgeted = [
      for (final b in categoryBudgets(
        categories: ref.watch(categoriesProvider).value ?? const <Category>[],
        limits: limits,
        spend: spend,
      ))
        if ((b.limit ?? 0) > 0) b,
    ]..sort((a, b) => used(b).compareTo(used(a)));
    return _Card(
      key: const Key('home.budgets'),
      title: 'Presupuesto del mes',
      route: AppRoutes.budget,
      child: budgeted.isEmpty
          ? StateView.empty(
              icon: Icons.track_changes_outlined,
              title: 'Aún no tienes topes',
              detail: 'Ponle un límite a una categoría y mira cuánto te queda.',
              actionLabel: 'Crear presupuesto',
              onAction: () => context.go(AppRoutes.budget),
            )
          : Column(
              children: [
                for (final c in budgeted.take(_maxRows))
                  SpendRow(
                    label: c.category.name,
                    amount: _money(
                      Money(c.spent, Currency.hnl),
                      hidden: hidden,
                    ),
                    detail:
                        'de '
                        '${_money(
                          Money(c.limit!, Currency.hnl),
                          hidden: hidden,
                        )}',
                    detailLast: true,
                    share: used(c),
                    color: used(c) > 1 ? OrdoColors.expense : OrdoColors.income,
                  ),
              ],
            ),
    );
  }
}

class _Goals extends ConsumerWidget {
  const _Goals();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hideAmountsProvider);
    final goals = ref.watch(goalsProvider).value ?? const <SavingsGoal>[];
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final balances = ref.watch(accountBalancesProvider);
    return _Card(
      key: const Key('home.goals'),
      title: 'Metas',
      route: AppRoutes.goals,
      child: goals.isEmpty
          ? StateView.empty(
              icon: Icons.flag_outlined,
              title: 'Aún no tienes metas',
              detail: 'Crea una y gana XP mientras ahorras.',
              actionLabel: 'Crear meta',
              onAction: () => context.go(AppRoutes.goals),
            )
          : Column(
              children: [
                for (final g in goals.take(_maxRows))
                  () {
                    final saved = goalProgress(g, accounts, balances);
                    return SpendRow(
                      label: g.name,
                      amount: _money(saved, hidden: hidden),
                      detail: 'de ${_money(g.target, hidden: hidden)}',
                      detailLast: true,
                      share: g.target.minorUnits == 0
                          ? 0
                          : saved.minorUnits / g.target.minorUnits,
                    );
                  }(),
              ],
            ),
    );
  }
}
