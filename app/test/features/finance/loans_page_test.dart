import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/personal_loans.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/loans_page.dart';

Transaction _tx(LoanRole role, int minor, String who) => Transaction(
  id: '$who$minor$role',
  userId: 'u',
  direction: role == LoanRole.lent
      ? TransactionDirection.expense
      : TransactionDirection.income,
  amount: Money(minor, Currency.hnl),
  occurredAt: DateTime(2026, 12, 10),
  source: TransactionSource.manual,
  status: TransactionStatus.confirmed,
  merchant: previousDebtName,
  loan: role,
  counterparty: who,
);

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  for (final size in [const Size(1400, 900), const Size(390, 900)]) {
    testWidgets('loans page lays out at ${size.width} px', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final loans = personalLoans([
        _tx(LoanRole.lent, 1000000, 'Angelly'),
        _tx(LoanRole.lent, 1000000, 'Michael'),
        _tx(LoanRole.lent, 9000000, 'Mi papá'),
        _tx(LoanRole.repaid, 250000, 'Mi papá'),
      ]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            personalLoansProvider.overrideWith((_) => Stream.value(loans)),
          ],
          child: const MaterialApp(home: LoansPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Mi papá', skipOffstage: false), findsOneWidget);
    });
  }
}
