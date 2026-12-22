import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/domain/category_budget.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_repository.dart';
import 'package:ordo/features/planning/presentation/budget_page.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/reports/domain/report.dart';
import 'package:ordo/features/reports/domain/report_period.dart';

final class _Repo extends Fake implements PlanningRepository {
  final saved = <Map<String, Object?>>[];

  @override
  Future<void> save(String table, Map<String, Object?> row) async =>
      saved.add(row);
}

Category _c(String id, String name, [String? parent]) => Category(
  id: id,
  name: name,
  icon: 'restaurant',
  isDefault: true,
  parentId: parent,
);

final List<Category> _categories = [
  _c('food', 'Comida'),
  _c('home', 'Comida para el hogar', 'food'),
  _c('me', 'Comida para mí', 'food'),
  _c('car', 'Transporte'),
];

Transaction _tx(String category, int minor) => Transaction(
  id: category,
  userId: 'u',
  direction: TransactionDirection.expense,
  amount: Money(minor, Currency.hnl),
  occurredAt: DateTime.now(),
  source: TransactionSource.manual,
  status: TransactionStatus.confirmed,
  merchant: 'Compra $category',
  categoryId: category,
);

final List<Transaction> _spending = [
  _tx('home', 200000),
  _tx('me', 50000),
  _tx('car', 90000),
];

Future<_Repo> _pumpPlan(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Repo();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        planningRepositoryProvider.overrideWithValue(repo),
        currentUserIdProvider.overrideWithValue('u'),
        categoriesProvider.overrideWith((_) => Stream.value(_categories)),
        budgetsProvider.overrideWith((_) => Stream.value(const [])),
        accountsProvider.overrideWith((_) => Stream.value(const <Account>[])),
        thisMonthMovementsProvider.overrideWith((_) => Stream.value(_spending)),
      ],
      child: const MaterialApp(home: BudgetPage()),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  test('budgets go to the parts, or to the whole with its own limit', () {
    expect(
      [for (final c in _categories.budgetable(const {})) c.id],
      ['home', 'me', 'car'],
    );
    expect(
      [
        for (final c in _categories.budgetable(const {'food': 1})) c.id,
      ],
      ['food', 'car'],
    );
    expect([for (final c in _categories.main) c.id], ['food', 'car']);
    expect(_categories.wholes['me']!.id, 'food');
    expect(_categories.wholes['car']!.id, 'car');
    // Its whole is gone.
    expect([_c('x', 'X', 'gone')].wholes['x']!.id, 'x');
  });

  test('its own limit covers the subcategories', () {
    List<CategoryBudget> of(Map<String, int> limits) => categoryBudgets(
      categories: _categories,
      limits: limits,
      spend: {'food': 1000, 'home': 200000, 'me': 50000, 'car': 90000},
    );
    final own = of({'food': 300000, 'me': 40000}).first;
    expect((own.spent, own.limit, own.covered), (251000, 300000, 251000));
    // Without it, only what has a limit counts against the total.
    final sum = of({'me': 40000}).first;
    expect((sum.spent, sum.limit, sum.covered), (251000, 40000, 50000));
    expect([for (final p in sum.parts) p.category.id], ['me', 'home']);
  });

  testWidgets('any category can get a subcategory', (tester) async {
    final repo = await _pumpPlan(tester);
    await tester.tap(find.byKey(const Key('budget.category.Transporte')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('budget.addPart')));
    await tester.pumpAndSettle();
    expect(find.text('Nueva subcategoría'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('category.name')), 'Gasolina');
    await tester.tap(find.byKey(const Key('category.save')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(repo.saved.single['name'], 'Gasolina');
    expect(repo.saved.single['parent_id'], 'car');
  });

  test('reports count the parts in their whole', () {
    final now = DateTime.now();
    final r = buildReport(
      period: ReportPeriod.of(ReportSpan.month, now),
      now: now,
      transactions: _spending,
      categories: _categories,
      currency: Currency.hnl,
    );
    expect(
      [for (final s in r.categories) (s.label, s.total.minorUnits)],
      [('Comida', 250000), ('Transporte', 90000)],
    );
  });

  testWidgets('the plan adds up the parts and lists them below', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          planningRepositoryProvider.overrideWithValue(_Repo()),
          categoriesProvider.overrideWith((_) => Stream.value(_categories)),
          budgetsProvider.overrideWith(
            (_) => Stream.value(const [
              Budget(
                id: 'b1',
                categoryId: 'home',
                amount: Money(300000, Currency.hnl),
              ),
              Budget(
                id: 'b2',
                categoryId: 'me',
                amount: Money(100000, Currency.hnl),
              ),
            ]),
          ),
          accountsProvider.overrideWith((_) => Stream.value(const <Account>[])),
          thisMonthMovementsProvider.overrideWith(
            (_) => Stream.value(_spending),
          ),
        ],
        child: const MaterialApp(home: BudgetPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Also the total of the month, as only food has limits.
    expect(find.text('L2,500.00 de L4,000.00'), findsNWidgets(2));
    // Closed until its arrow is tapped.
    expect(find.text('Comida para mí'), findsNothing);
    expect(find.byKey(const Key('budget.open.Transporte')), findsNothing);
    await tester.tap(find.byKey(const Key('budget.open.Comida')));
    await tester.pumpAndSettle();
    expect(find.text('L500.00 de L1,000.00'), findsOneWidget);
    expect(find.byKey(const Key('budget.limit.Comida')), findsNothing);
    expect(
      find.byKey(const Key('budget.limit.Comida para mí')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('budget.category.Comida')));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 gastos este mes'), findsOneWidget);
    expect(find.text('Editar tope'), findsNothing);
  });
}
