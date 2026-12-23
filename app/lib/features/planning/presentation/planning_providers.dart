import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/data/sync/sync_engine.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/frequent_expenses.dart';
import 'package:ordo/features/finance/domain/money_month.dart';
import 'package:ordo/features/finance/domain/month_insights.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/domain/budget_suggestion.dart';
import 'package:ordo/features/planning/domain/card_room.dart';
import 'package:ordo/features/planning/domain/category_budget.dart';
import 'package:ordo/features/planning/domain/month_close.dart';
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

/// What the user buys most often, to write it down again in one tap.
final frequentExpensesProvider = Provider<List<FrequentExpense>>(
  (ref) => frequentExpenses(
    ref.watch(recentMovementsProvider).value ?? const [],
    DateTime.now(),
  ),
);

/// Loans, card statements and recurring payments due in the next month.
final dueSoonProvider = Provider<List<DueItem>>((ref) {
  final now = DateTime.now();
  final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
  final refs = <String>{
    for (final t
        in ref.watch(recentMovementsProvider).value ?? const <Transaction>[])
      ?t.externalRef,
  };
  final recurring =
      ref.watch(recurringProvider).value ?? const <RecurringPayment>[];
  final month = ref.watch(moneyMonthsProvider).current;
  final salaries = recurring.where(
    (r) => r.active && r.isIncome && isSalaryName(r.name),
  );
  // A salary that came early is not still to come. With fortnightly pay, one
  // doesn't stand for the other.
  if (month.paid && salaries.length == 1) {
    refs.add(salaries.single.refFor(month.month));
  }
  return dueSoon(
    today: now,
    accounts: accounts,
    balances: ref.watch(accountBalancesProvider),
    loans: [
      for (final p in upcomingPayments(accounts, now))
        (p.account, p.due, p.amount),
    ],
    recurring: recurring,
    createdRefs: refs,
  );
});

/// Confirmed movements of the user's month named `month`, for budgets and the
/// month close.
Stream<List<Transaction>> _watchMonthMovements(Ref ref, DateTime month) =>
    watchMonth(ref, month).map(_confirmed);

List<Transaction> _confirmed(List<Transaction> txs) => [
  for (final t in txs)
    if (t.status == TransactionStatus.confirmed) t,
];

/// Movements of the user's running month, since the last salary (not the
/// month chosen on Hoy).
final thisMonthMovementsProvider = StreamProvider<List<Transaction>>((ref) {
  final month = ref.watch(
    moneyMonthsProvider.select((months) => months.current.month),
  );
  return _watchMonthMovements(ref, month);
});

/// Movements of the user's month before the running one.
final lastMonthMovementsProvider = StreamProvider<List<Transaction>>((ref) {
  final month = ref.watch(
    moneyMonthsProvider.select((months) => months.current.month),
  );
  return _watchMonthMovements(ref, DateTime(month.year, month.month - 1));
});

/// HNL budgets by category id.
final budgetLimitsProvider = Provider<Map<String, int>>(
  (ref) => {
    for (final b in ref.watch(budgetsProvider).value ?? const <Budget>[])
      if (b.amount.currency == Currency.hnl) b.categoryId: b.amount.minorUnits,
  },
);

/// Monthly income from the active fixed payments, in HNL; 0 without any.
final fixedIncomeProvider = Provider<int>(
  (ref) => [
    for (final r
        in ref.watch(recurringProvider).value ?? const <RecurringPayment>[])
      if (r.active &&
          r.direction == TransactionDirection.income &&
          r.amount.currency == Currency.hnl)
        r.amount.minorUnits,
  ].fold(0, (a, b) => a + b),
);

/// Room left on the credit card before it takes from the savings. Null while
/// loading or without a card, a fixed income or budgets.
final cardRoomProvider = Provider<CardRoom?>((ref) {
  final accounts = ref.watch(accountsProvider).value;
  final categories = ref.watch(categoriesProvider).value;
  final thisMonth = ref.watch(thisMonthMovementsProvider).value;
  final lastMonth = ref.watch(lastMonthMovementsProvider).value;
  if (accounts == null ||
      categories == null ||
      thisMonth == null ||
      lastMonth == null) {
    return null;
  }
  final limits = ref.watch(budgetLimitsProvider);
  final except = {
    for (final c in categories)
      if (const {loansCategory, 'imprevistos'}.contains(c.name.toLowerCase()))
        c.id,
  };
  return cardRoom(
    income: ref.watch(fixedIncomeProvider),
    budgeted: categoryBudgets(
      categories: categories,
      limits: limits,
      spend: const {},
    ).fold(0, (sum, b) => sum + (b.limit ?? 0)),
    accounts: accounts,
    balances: ref.watch(accountBalancesProvider),
    offCardByMonth: [
      for (final month in [thisMonth, lastMonth])
        offCardSpending(month, accounts, except: except),
    ],
  );
});

/// When the biggest fixed income arrives next. Null without any.
final nextPaydayProvider = Provider<DateTime?>((ref) {
  RecurringPayment? main;
  for (final r
      in ref.watch(recurringProvider).value ?? const <RecurringPayment>[]) {
    if (r.active &&
        r.direction == TransactionDirection.income &&
        r.amount.currency == Currency.hnl &&
        r.amount.minorUnits > (main?.amount.minorUnits ?? 0)) {
      main = r;
    }
  }
  if (main == null) return null;
  final now = DateTime.now();
  final next = nextPayday(main.dayOfMonth, now);
  // When this month's salary came early, the next one is a month later.
  final month = ref.watch(moneyMonthsProvider).current;
  return month.paid && month.month == DateTime(next.year, next.month)
      ? nextPayday(main.dayOfMonth, next)
      : next;
});

/// What is spent in a month per category (HNL): the higher of this month and
/// the last one, so a month that just started doesn't look cheap. A category
/// with its own limit includes its subcategories.
final typicalSpendProvider = Provider<Map<String, int>>((ref) {
  final result = <String, int>{};
  final limits = ref.watch(budgetLimitsProvider);
  final wholes =
      (ref.watch(categoriesProvider).value ?? const <Category>[]).wholes;
  for (final txs in [
    ref.watch(thisMonthMovementsProvider).value,
    ref.watch(lastMonthMovementsProvider).value,
  ]) {
    final month = spendByCategory(txs ?? const [], Currency.hnl);
    for (final MapEntry(key: id, value: spent) in {...month}.entries) {
      final whole = wholes[id]?.id;
      if (whole != id && limits.containsKey(whole)) {
        month[whole] = (month[whole] ?? 0) + spent;
      }
    }
    for (final MapEntry(key: id, value: spent) in month.entries) {
      if (id != null && spent > (result[id] ?? 0)) result[id] = spent;
    }
  }
  return result;
});

/// Main categories shown with their subcategories on the plan.
final openCategoriesProvider = NotifierProvider<OpenCategories, Set<String>>(
  OpenCategories.new,
);

class OpenCategories extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void toggle(String id) =>
      state = state.contains(id) ? ({...state}..remove(id)) : {...state, id};

  void open(String id) => state = {...state, id};
}

/// Suggested budget per category id for a monthly income, in HNL.
// The family type is long and says nothing new.
// ignore: specify_nonobvious_property_types
final suggestedBudgetsProvider = Provider.family<Map<String, int>, int>((
  ref,
  income,
) {
  final all = ref.watch(categoriesProvider).value ?? const <Category>[];
  final limits = ref.watch(budgetLimitsProvider);
  final categories = all.budgetable(limits);
  final wholes = all.wholes;
  final fixed = <String, int>{};
  void add(String? category, Money amount) {
    if (category == null || amount.currency != Currency.hnl) return;
    final whole = wholes[category]?.id;
    final id = whole != null && limits.containsKey(whole) ? whole : category;
    fixed[id] = (fixed[id] ?? 0) + amount.minorUnits;
  }

  for (final r
      in ref.watch(recurringProvider).value ?? const <RecurringPayment>[]) {
    if (r.active && r.direction == TransactionDirection.expense) {
      add(r.categoryId, r.amount);
    }
  }
  final loans = [
    for (final c in categories)
      if (c.name.toLowerCase() == loansCategory) c.id,
  ].firstOrNull;
  final balances = ref.watch(accountBalancesProvider);
  for (final a in ref.watch(accountsProvider).value ?? const <Account>[]) {
    final installment = a.loanInstallment;
    // A loan already paid has nothing due.
    if (a.kind == AccountKind.loan &&
        installment != null &&
        (balances[a.id]?.minorUnits ?? -1) < 0) {
      add(loans, installment);
    }
  }
  return suggestBudgets(
    income: income,
    categories: {for (final c in categories) c.id: c.name},
    typical: ref.watch(typicalSpendProvider),
    fixed: fixed,
  );
});

IconData categoryIcon(String key) => switch (key) {
  'restaurant' => Icons.restaurant,
  'dining' => Icons.dinner_dining_outlined,
  'fastfood' => Icons.fastfood_outlined,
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
  'loan' => Icons.request_quote_outlined,
  'percent' => Icons.percent,
  'emergency' => Icons.emergency_outlined,
  'water' => Icons.water_drop_outlined,
  'book' => Icons.menu_book_outlined,
  'run' => Icons.directions_run,
  'bike' => Icons.directions_bike,
  'walk' => Icons.directions_walk,
  'sleep' => Icons.bedtime_outlined,
  'meditate' => Icons.self_improvement,
  'fruit' => Icons.eco_outlined,
  'no_smoking' => Icons.smoke_free,
  'clean' => Icons.cleaning_services_outlined,
  'game' => Icons.sports_esports_outlined,
  'coffee' => Icons.local_cafe_outlined,
  'music' => Icons.headphones_outlined,
  _ => Icons.sell_outlined,
};

/// Icons the user can pick for their own categories and goals.
const pickableIcons = [
  'tag',
  'restaurant',
  'dining',
  'fastfood',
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
  'loan',
  'percent',
  'emergency',
];

const habitIcons = [
  'fitness',
  'run',
  'bike',
  'walk',
  'water',
  'fruit',
  'restaurant',
  'sleep',
  'meditate',
  'book',
  'school',
  'no_smoking',
  'clean',
  'medical',
  'pets',
];

const rewardIcons = [
  'redeem',
  'coffee',
  'restaurant',
  'fastfood',
  'movie',
  'game',
  'music',
  'checkroom',
  'devices',
  'travel',
  'sleep',
  'celebration',
];

/// The budgets each month closed with.
final closeRecordsProvider = StreamProvider<List<CloseRecord>>(
  (ref) => ref.watch(planningRepositoryProvider).watchCloses(),
);

/// Every month with movements, newest first. The first one may be running.
final monthClosesProvider = Provider<List<MonthClose>>((ref) {
  final months = ref.watch(moneyMonthsProvider);
  return monthCloses(
    calendar: months,
    transactions: ref.watch(allMovementsProvider).value ?? const [],
    categories: ref.watch(categoriesProvider).value ?? const [],
    limits: ref.watch(budgetLimitsProvider),
    records: ref.watch(closeRecordsProvider).value ?? const [],
  );
});

/// The month the salary just closed, until the user sees its close. Null
/// while its figures are still loading.
final pendingCloseProvider = Provider<MonthClose?>((ref) {
  final loaded = [
    ref.watch(allMovementsProvider),
    ref.watch(categoriesProvider),
    ref.watch(budgetsProvider),
    ref.watch(closeRecordsProvider),
  ].every((v) => v.hasValue);
  if (!loaded || ref.watch(syncPhaseProvider).value == SyncPhase.syncing) {
    return null;
  }
  final months = ref.watch(moneyMonthsProvider);
  final current = months.current;
  if (!current.paid ||
      daysBetween(current.from, months.today) > closeNoticeDays) {
    return null;
  }
  final closed = months.previous(current);
  final seen = ref
      .watch(closeRecordsProvider)
      .requireValue
      .any((r) => r.isOf(closed));
  if (seen) return null;
  for (final c in ref.watch(monthClosesProvider)) {
    if (c.period == closed) return c;
  }
  return null;
});

/// The month picked on the close page; null is the last closed one.
final shownCloseProvider = NotifierProvider<ShownClose, DateTime?>(
  ShownClose.new,
);

class ShownClose extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  // A setter would hide that it moves the page to another month.
  // ignore: use_setters_to_change_properties
  void show(DateTime month) => state = month;
}
