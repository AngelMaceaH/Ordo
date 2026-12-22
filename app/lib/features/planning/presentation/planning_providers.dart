import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_insights.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';

final categoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(planningRepositoryProvider).watchCategories(),
);

final budgetsProvider = StreamProvider<List<Budget>>(
  (ref) => ref.watch(planningRepositoryProvider).watchBudgets(),
);

final recurringProvider = StreamProvider<List<RecurringPayment>>(
  (ref) => ref.watch(planningRepositoryProvider).watchRecurring(),
);

final goalsProvider = StreamProvider<List<SavingsGoal>>(
  (ref) => ref.watch(planningRepositoryProvider).watchGoals(),
);

/// Movements of the last six months (any status), for streaks, challenges
/// and remembering each merchant's category.
final recentMovementsProvider = StreamProvider<List<Transaction>>((ref) {
  final now = DateTime.now();
  return ref
      .watch(transactionRepositoryProvider)
      .watchRange(
        from: DateTime(now.year, now.month - 6),
        to: DateTime(now.year, now.month + 2),
      );
});

/// The category last used for each merchant (lowercased), to suggest it.
final merchantCategoryProvider = Provider<Map<String, String>>((ref) {
  final txs = ref.watch(recentMovementsProvider).value ?? const [];
  final result = <String, String>{};
  // Oldest first, so the newest choice wins.
  for (final t in txs.reversed) {
    final m = t.merchant?.trim().toLowerCase();
    final c = t.categoryId;
    if (m != null && m.isNotEmpty && c != null) result[m] = c;
  }
  return result;
});

/// Loans, card statements and recurring payments due in the next month.
final dueSoonProvider = Provider<List<DueItem>>((ref) {
  final now = DateTime.now();
  final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
  final refs = <String>{
    for (final t
        in ref.watch(recentMovementsProvider).value ?? const <Transaction>[])
      ?t.externalRef,
  };
  return dueSoon(
    today: now,
    accounts: accounts,
    balances: ref.watch(accountBalancesProvider),
    loans: [
      for (final p in upcomingPayments(accounts, now))
        (p.account, p.due, p.amount),
    ],
    recurring: ref.watch(recurringProvider).value ?? const [],
    createdRefs: refs,
  );
});

/// Confirmed movements of `month` with installments spread, for budgets,
/// challenges and the month close.
Stream<List<Transaction>> _watchMonthMovements(Ref ref, DateTime month) {
  final range = monthRange(month);
  return ref
      .watch(transactionRepositoryProvider)
      .watchRange(
        from: DateTime(month.year, month.month - installmentLookbackMonths),
        to: range.to,
      )
      .map(
        (txs) => spreadInstallments(
          txs.where((t) => t.status == TransactionStatus.confirmed),
          month,
        ),
      );
}

/// This calendar month's movements (not the month chosen on Hoy).
final thisMonthMovementsProvider = StreamProvider<List<Transaction>>((ref) {
  final now = DateTime.now();
  return _watchMonthMovements(ref, DateTime(now.year, now.month));
});

/// Last calendar month's movements.
final lastMonthMovementsProvider = StreamProvider<List<Transaction>>((ref) {
  final now = DateTime.now();
  return _watchMonthMovements(ref, DateTime(now.year, now.month - 1));
});

/// HNL budgets by category id.
final budgetLimitsProvider = Provider<Map<String, int>>(
  (ref) => {
    for (final b in ref.watch(budgetsProvider).value ?? const <Budget>[])
      if (b.amount.currency == Currency.hnl) b.categoryId: b.amount.minorUnits,
  },
);

IconData categoryIcon(String key) => switch (key) {
  'restaurant' => Icons.restaurant,
  'dining' => Icons.dinner_dining_outlined,
  'shopping_cart' => Icons.shopping_cart_outlined,
  'directions_car' => Icons.directions_car_outlined,
  'medical' => Icons.medical_services_outlined,
  'home' => Icons.home_outlined,
  'bolt' => Icons.bolt,
  'subscriptions' => Icons.subscriptions_outlined,
  'movie' => Icons.movie_outlined,
  'checkroom' => Icons.checkroom,
  'school' => Icons.school_outlined,
  'redeem' => Icons.redeem,
  'pets' => Icons.pets,
  'fitness' => Icons.fitness_center,
  'travel' => Icons.flight_takeoff,
  'savings' => Icons.savings_outlined,
  'shield' => Icons.shield_outlined,
  'devices' => Icons.devices_other,
  'celebration' => Icons.celebration_outlined,
  _ => Icons.sell_outlined,
};

/// Icons the user can pick for their own categories and goals.
const pickableIcons = [
  'tag',
  'restaurant',
  'dining',
  'shopping_cart',
  'directions_car',
  'medical',
  'home',
  'bolt',
  'subscriptions',
  'movie',
  'checkroom',
  'school',
  'redeem',
  'pets',
  'fitness',
  'travel',
  'savings',
  'shield',
  'devices',
  'celebration',
];
