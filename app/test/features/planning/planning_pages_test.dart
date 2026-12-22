import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';
import 'package:ordo/features/planning/domain/month_close.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_repository.dart';
import 'package:ordo/features/planning/presentation/budget_page.dart';
import 'package:ordo/features/planning/presentation/goals_page.dart';
import 'package:ordo/features/planning/presentation/month_close_page.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/planning/presentation/recurring_page.dart';

final class _FakeRepo implements PlanningRepository {
  final claims = <String>[];
  final periods = <String, DateTime>{};
  final budgets = <String, int?>{};

  @override
  Stream<List<Category>> watchCategories() => Stream.value(const []);
  @override
  Stream<List<Budget>> watchBudgets() => Stream.value(const []);
  @override
  Stream<List<RecurringPayment>> watchRecurring() => Stream.value(const []);
  @override
  Stream<List<SavingsGoal>> watchGoals() => Stream.value(const []);
  @override
  Stream<List<CloseRecord>> watchCloses() => Stream.value(const []);
  @override
  Future<void> recordClose(CloseRecord record) async {}
  @override
  Future<void> save(String table, Map<String, Object?> row) async {}
  @override
  Future<void> remove(String table, String id) async {}
  @override
  Future<void> setBudget(String c, String cur, int? amount) async {
    budgets[c] = amount;
  }

  @override
  Future<int> claimGoal(String goalId) async {
    claims.add('goal:$goalId');
    return 40;
  }

  @override
  Future<bool> claimChallenge(String code, DateTime period) async {
    periods[code] = period;
    claims.add(code);
    return code == 'save_10';
  }

  @override
  Future<Map<String, int>> xpEarned(DateTime from, DateTime to) async => {
    'income_logged': 30,
    'challenge_save_10': 150,
  };
}

final _now = DateTime.now();

Transaction _tx(
  TransactionDirection d,
  int minor, {
  String? category,
  String account = 'd',
  int monthsAgo = 0,
}) => Transaction(
  id: 't$minor$d$monthsAgo',
  userId: 'u',
  direction: d,
  amount: Money(minor, Currency.hnl),
  occurredAt: DateTime(_now.year, _now.month - monthsAgo, 1, 10),
  source: TransactionSource.manual,
  status: TransactionStatus.confirmed,
  accountId: account,
  categoryId: category,
  merchant: 'Tienda $minor',
);

const _food = Category(
  id: 'food',
  name: 'Comida',
  icon: 'restaurant',
  isDefault: true,
);
const _fun = Category(
  id: 'fun',
  name: 'Entretenimiento',
  icon: 'movie',
  isDefault: true,
);

const _accounts = [
  Account(
    id: 'd',
    name: 'Débito',
    kind: AccountKind.debit,
    currency: Currency.hnl,
  ),
  Account(
    id: 's',
    name: 'Ahorro',
    kind: AccountKind.savings,
    currency: Currency.hnl,
  ),
  Account(
    id: 'c',
    name: 'Crédito',
    kind: AccountKind.credit,
    currency: Currency.hnl,
    paymentDay: 24,
    statementDay: 5,
  ),
];

final List<Transaction> _thisMonth = [
  _tx(TransactionDirection.income, 2000000),
  _tx(TransactionDirection.expense, 300000, category: 'food'),
  _tx(TransactionDirection.expense, 90000, category: 'fun'),
  _tx(TransactionDirection.expense, 45000),
];

final List<Transaction> _lastMonth = [
  _tx(TransactionDirection.income, 2500000, monthsAgo: 1),
  _tx(TransactionDirection.expense, 400000, category: 'food', monthsAgo: 1),
];

List<Override> _overrides(_FakeRepo repo, {List<Transaction>? all}) => [
  planningRepositoryProvider.overrideWithValue(repo),
  accountsProvider.overrideWith((_) => Stream.value(_accounts)),
  accountBalancesProvider.overrideWithValue({
    'd': const Money(1500000, Currency.hnl),
    's': const Money(800000, Currency.hnl),
    'c': const Money(-1258773, Currency.hnl),
  }),
  categoriesProvider.overrideWith((_) => Stream.value(const [_food, _fun])),
  budgetsProvider.overrideWith(
    (_) => Stream.value([
      const Budget(
        id: 'b',
        categoryId: 'food',
        amount: Money(250000, Currency.hnl),
      ),
    ]),
  ),
  recurringProvider.overrideWith(
    (_) => Stream.value([
      const RecurringPayment(
        id: 'r',
        name: 'Netflix',
        direction: TransactionDirection.expense,
        amount: Money(35000, Currency.hnl),
        dayOfMonth: 15,
        active: true,
        accountId: 'c',
      ),
    ]),
  ),
  goalsProvider.overrideWith(
    (_) => Stream.value([
      SavingsGoal(
        id: 'g',
        name: 'Fondo de emergencia',
        icon: 'shield',
        target: const Money(3000000, Currency.hnl),
        targetDate: DateTime(_now.year + 1, _now.month),
      ),
    ]),
  ),
  thisMonthMovementsProvider.overrideWith((_) => Stream.value(_thisMonth)),
  lastMonthMovementsProvider.overrideWith((_) => Stream.value(_lastMonth)),
  allMovementsProvider.overrideWith(
    (_) => Stream.value(all ?? [..._thisMonth, ..._lastMonth]),
  ),
  recentMovementsProvider.overrideWith(
    (_) => Stream.value([..._thisMonth, ..._lastMonth]),
  ),
  userStatsProvider.overrideWith(
    (_) => Stream.value(
      const UserStats(totalXp: 500, currentStreak: 4, longestStreak: 9),
    ),
  ),
  monthlySpendProvider.overrideWithValue(const Money(400000, Currency.hnl)),
];

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  final pages = <String, Widget>{
    'budget': const BudgetPage(),
    'recurring': const RecurringPage(),
    'goals': const GoalsPage(),
    'month close': const MonthClosePage(),
  };

  for (final size in [
    const Size(1400, 1000),
    const Size(768, 1000),
    const Size(390, 900),
  ]) {
    for (final MapEntry(key: name, value: page) in pages.entries) {
      testWidgets('$name page lays out at ${size.width} px', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final repo = _FakeRepo();
        await tester.pumpWidget(
          ProviderScope(
            overrides: _overrides(repo),
            child: MaterialApp(home: page),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('suggests budgets from the income and saves them', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FakeRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(repo),
        child: const MaterialApp(home: BudgetPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('budget.suggest')));
    await tester.pumpAndSettle();
    // No fixed income yet: it has to be typed.
    expect(find.textContaining('Escribe tu ingreso'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('budget.income')), '34000');
    await tester.pumpAndSettle();
    expect(find.textContaining('para ahorrar'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('budget.suggested.Entretenimiento')),
      '700',
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('budget.applySuggested')));
    await tester.pumpAndSettle();
    // The share of a category without a guide, and the amount typed over.
    expect(repo.budgets, {'food': 65000, 'fun': 70000});
    expect(find.byKey(const Key('budget.suggestions')), findsNothing);
  });

  testWidgets('budget page shows spend against the budget', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(_FakeRepo()),
        child: const MaterialApp(home: BudgetPage()),
      ),
    );
    await tester.pumpAndSettle();
    // In the summary and in its category.
    expect(find.text('L3,000.00 de L2,500.00'), findsNWidgets(2));
    expect(find.text('Te pasaste por'), findsOneWidget);
    expect(find.textContaining('1 gasto sin categoría'), findsOneWidget);

    // Tapping a category lists its movements; the limit has its own button.
    await tester.tap(find.byKey(const Key('budget.category.Comida')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('budget.categoryMovements')), findsOneWidget);
    expect(find.textContaining('gasto'), findsWidgets);
    expect(find.text('Editar tope'), findsOneWidget);
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('budget.limit.Comida')), findsOneWidget);
  });

  testWidgets('recurring page lists the fixed payments', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(_FakeRepo()),
        child: const MaterialApp(home: RecurringPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Netflix'), findsOneWidget);
    expect(find.textContaining('El 15 de cada mes'), findsOneWidget);
  });

  testWidgets('goals page claims challenges and goal milestones', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FakeRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(repo),
        child: const MaterialApp(home: GoalsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.claims, containsAll(['no_card_week', 'save_10', 'goal:g']));
    expect(find.text('4 días'), findsOneWidget);
    expect(find.text('Fondo de emergencia'), findsOneWidget);
    // L8,000 of L30,000 in all savings accounts.
    expect(find.textContaining('L8,000.00 de L30,000.00'), findsOneWidget);
  });

  testWidgets('a salary closes the month of its challenges', (tester) async {
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Transaction at(DateTime day, String name, TransactionDirection d) =>
        Transaction(
          id: '$name$day',
          userId: 'u',
          direction: d,
          amount: const Money(3400000, Currency.hnl),
          occurredAt: day,
          source: TransactionSource.manual,
          status: TransactionStatus.confirmed,
          merchant: name,
        );
    // Paid on Dec 30, with the calendar's December still running.
    final all = [
      at(DateTime(2026, 11, 30, 9), 'Salario', TransactionDirection.income),
      at(DateTime(2026, 12, 5, 9), 'Tienda', TransactionDirection.expense),
      at(DateTime(2026, 12, 30, 9), 'Salario', TransactionDirection.income),
    ];
    for (final page in const [GoalsPage(), MonthClosePage()]) {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            ..._overrides(repo, all: all),
            clockProvider.overrideWith(
              (_) => Stream.value(DateTime(2026, 12, 30, 10)),
            ),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (_, ref, _) =>
                  ref.watch(clockProvider).hasValue ? page : const SizedBox(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final code in ['save_10', 'under_budget', 'savings_4']) {
        expect(repo.periods[code], DateTime(2026, 12), reason: '$page $code');
      }
    }
  });

  testWidgets('month close sums last month and earned XP', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(_FakeRepo()),
        child: const MaterialApp(home: MonthClosePage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('L21,000.00'), findsOneWidget);
    expect(find.text('+180'), findsOneWidget);
    expect(find.textContaining('84 %'), findsWidgets);
  });
}
