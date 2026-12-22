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

final class _Repo extends Fake implements PlanningRepository {
  final budgets = <String, int?>{};

  @override
  Future<void> setBudget(String id, String currency, int? amount) async =>
      budgets[id] = amount;
}

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  // The page itself does not read the salary nor the accounts, so they only
  // start loading once the dialog is open.
  testWidgets('starts from the fixed salary and the loan installment', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _Repo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          planningRepositoryProvider.overrideWithValue(repo),
          categoriesProvider.overrideWith(
            (_) => Stream.value(const [
              Category(
                id: 'loans',
                name: 'Préstamos',
                icon: 'loan',
                isDefault: true,
              ),
              Category(
                id: 'health',
                name: 'Salud',
                icon: 'medical',
                isDefault: true,
              ),
            ]),
          ),
          budgetsProvider.overrideWith((_) => Stream.value(const [])),
          recurringProvider.overrideWith(
            (_) => Stream.value(const [
              RecurringPayment(
                id: 'r',
                name: 'Salario',
                direction: TransactionDirection.income,
                amount: Money(3400000, Currency.hnl),
                dayOfMonth: 1,
                active: true,
              ),
            ]),
          ),
          accountsProvider.overrideWith(
            (_) => Stream.value(const [
              Account(
                id: 'l',
                name: 'Préstamo',
                kind: AccountKind.loan,
                currency: Currency.hnl,
                loanInstallment: Money(258637, Currency.hnl),
                paymentDay: 20,
              ),
            ]),
          ),
          accountBalancesProvider.overrideWithValue({
            'l': const Money(-510109, Currency.hnl),
          }),
          thisMonthMovementsProvider.overrideWith(
            (_) => Stream.value(const []),
          ),
          lastMonthMovementsProvider.overrideWith(
            (_) => Stream.value(const []),
          ),
        ],
        child: const MaterialApp(home: BudgetPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('budget.suggest')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('budget.applySuggested')));
    await tester.pumpAndSettle();
    expect(repo.budgets, {'loans': 260000, 'health': 135000});
  });
}
