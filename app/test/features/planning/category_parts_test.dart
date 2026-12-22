import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_repository.dart';
import 'package:ordo/features/planning/presentation/budget_page.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/reports/domain/report.dart';
import 'package:ordo/features/reports/domain/report_period.dart';

final class _Repo extends Fake implements PlanningRepository {}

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

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  test('movements and budgets go to the parts, not the whole', () {
    expect(
      [for (final c in _categories.assignable) c.id],
      [
        'home',
        'me',
        'car',
      ],
    );
    expect(_categories.wholes['me']!.id, 'food');
    expect(_categories.wholes['car']!.id, 'car');
    // Its whole is gone.
    expect([_c('x', 'X', 'gone')].wholes['x']!.id, 'x');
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
