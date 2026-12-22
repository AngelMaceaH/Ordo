import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/movements_page.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

Transaction _tx(String id, int minor, TransactionDirection d) => Transaction(
  id: id,
  userId: 'u',
  direction: d,
  amount: Money(minor, Currency.hnl),
  occurredAt: DateTime(2026, 12, 3, 12),
  source: TransactionSource.manual,
  status: TransactionStatus.confirmed,
  merchant: 'Comercio $id con un nombre bastante largo para probar',
  note: 'Nota',
  accountId: 'a',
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
  }
}
