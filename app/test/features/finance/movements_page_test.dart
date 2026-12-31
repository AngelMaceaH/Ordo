import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/movement_filter.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/movements_page.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

Transaction _tx(
  String id,
  int minor,
  TransactionDirection d, {
  Currency currency = Currency.hnl,
  LoanRole? loan,
  int? installments,
}) => Transaction(
  id: id,
  userId: 'u',
  direction: d,
  amount: Money(minor, currency),
  occurredAt: DateTime(2026, 12, 3, 12),
  source: TransactionSource.manual,
  status: TransactionStatus.confirmed,
  merchant: 'Comercio $id con un nombre bastante largo para probar',
  note: 'Nota',
  accountId: 'a',
  loan: loan,
  counterparty: loan == null ? null : 'Ana',
  installments: installments,
);

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  test('bank names in capitals become readable', () {
    expect(readableName('SUPERMERCADO LA COLONIA'), 'Supermercado La Colonia');
    expect(readableName('PIZZA HUT'), 'Pizza Hut');
    expect(readableName('KFC  MALL'), 'KFC  Mall');
    expect(readableName('UNO'), 'UNO');
    expect(readableName('Netflix'), 'Netflix');
    expect(readableName('504 *12'), '504 *12');
  });

  for (final size in [const Size(1500, 1000), const Size(390, 900)]) {
    testWidgets('movements page lays out at ${size.width} px', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileProvider.overrideWith((_) async => null),
            accountsProvider.overrideWith(
              (_) => Stream.value(const [
                Account(
                  id: 'a',
                  name: 'Débito Lempiras 5030',
                  kind: AccountKind.debit,
                  currency: Currency.hnl,
                ),
              ]),
            ),
            categoriesProvider.overrideWith((_) => Stream.value(const [])),
            filteredMovementsProvider.overrideWithValue(
              AsyncValue.data([
                _tx('1', 296000, TransactionDirection.expense),
                _tx('2', 500000, TransactionDirection.income),
              ]),
            ),
          ],
          child: const MaterialApp(home: MovementsPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Movimientos'), findsWidgets);
      expect(
        find.textContaining('Comercio 1', skipOffstage: false),
        findsOneWidget,
      );
    });

    testWidgets('expenses end with their total at ${size.width} px', (
      tester,
    ) async {
      const expense = TransactionDirection.expense;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Future<void> pump(List<Transaction> all, TransactionDirection? only) =>
          tester.pumpWidget(
            ProviderScope(
              key: UniqueKey(),
              overrides: [
                profileProvider.overrideWith((_) async => null),
                accountsProvider.overrideWith((_) => Stream.value(const [])),
                categoriesProvider.overrideWith((_) => Stream.value(const [])),
                movementFilterProvider.overrideWithBuild(
                  (_, _) => MovementFilter(direction: only),
                ),
                filteredMovementsProvider.overrideWith(
                  (ref) => AsyncValue.data(
                    applyMovementFilter(all, ref.watch(movementFilterProvider)),
                  ),
                ),
              ],
              child: const MaterialApp(home: MovementsPage()),
            ),
          );
      final row = find.byKey(
        const Key('movements.total'),
        skipOffstage: false,
      );
      Finder inRow(String text) => find.descendant(
        of: row,
        matching: find.text(text, skipOffstage: false),
        skipOffstage: false,
      );

      // More than a page of them: the total has them all.
      final many = [
        for (var i = 0; i < 120; i++) _tx('$i', 1050, expense),
        _tx('lent', 700000, expense, loan: LoanRole.lent),
      ];
      await pump(many, expense);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(inRow('L1,260.00'), findsOneWidget);
      expect(find.text('L1,260.00', skipOffstage: false), findsNWidgets(2));
      expect(find.text('120 gastos', skipOffstage: false), findsOneWidget);
      expect(find.textContaining('Sin incluir'), findsNothing);

      // What it leaves out is told.
      await pump([
        _tx('1', 10000, expense),
        _tx('2', 2000, expense, currency: Currency.usd),
        _tx('3', 600000, expense, installments: 6),
      ], expense);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(inRow('L100.00'), findsOneWidget);
      expect(
        inRow(r'Sin incluir $20.00 ni 1 compra a cuotas'),
        findsOneWidget,
      );

      await pump(many, null);
      await tester.pumpAndSettle();
      expect(row, findsNothing);
    });
  }
}
