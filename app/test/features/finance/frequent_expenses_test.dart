import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/frequent_expenses.dart';

Transaction _tx(
  int day,
  int minor,
  String name, {
  int month = 12,
  String? ref,
  TransactionDirection direction = TransactionDirection.expense,
}) => Transaction(
  id: '$month-$day-$name',
  userId: 'u',
  direction: direction,
  amount: Money(minor, Currency.hnl),
  occurredAt: DateTime(2026, month, day),
  source: TransactionSource.email,
  status: TransactionStatus.confirmed,
  merchant: name,
  externalRef: ref,
);

void main() {
  final now = DateTime(2026, 12, 22);

  test('the most bought first, with its latest and usual amount', () {
    final all = frequentExpenses([
      for (final d in [3, 9, 5]) _tx(d, d * 100, 'Puma'),
      for (final d in [1, 2, 8, 4]) _tx(d, d == 8 ? 900 : 500, 'CAFÉ'),
      _tx(1, 100, 'Diunsa'),
    ], now);
    expect([for (final f in all) f.last.merchant], ['CAFÉ', 'Puma']);
    expect(all.first.last.occurredAt.day, 8);
    expect(all.first.usual, const Money(500, Currency.hnl));
    expect(all.last.usual, isNull);
  });

  test('not what is old, fixed or income', () {
    expect(
      frequentExpenses([
        for (var d = 1; d < 5; d++) ...[
          _tx(d, 100, 'Viejo', month: 8),
          _tx(d, 100, 'Netflix', ref: 'recurring:r:$d'),
          _tx(d, 100, 'Venta', direction: TransactionDirection.income),
        ],
      ], now),
      isEmpty,
    );
  });
}
