import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';

Transaction tx(
  int minor,
  Currency c, {
  TransactionDirection direction = TransactionDirection.expense,
  TransactionStatus status = TransactionStatus.confirmed,
}) => Transaction(
  id: uuidV4(),
  userId: 'u',
  direction: direction,
  amount: Money(minor, c),
  occurredAt: DateTime(2026, 12, 5),
  source: TransactionSource.manual,
  status: status,
);

void main() {
  test('summarize keeps currencies apart and skips pending captures', () {
    final totals = summarize([
      tx(1000, Currency.hnl),
      tx(250, Currency.hnl),
      tx(5000, Currency.hnl, direction: TransactionDirection.income),
      tx(999, Currency.hnl, status: TransactionStatus.pendingReview),
      tx(300, Currency.usd),
    ]);

    expect(totals[Currency.hnl]!.expense, const Money(1250, Currency.hnl));
    expect(totals[Currency.hnl]!.income, const Money(5000, Currency.hnl));
    expect(totals[Currency.hnl]!.net, const Money(3750, Currency.hnl));
    expect(totals[Currency.usd]!.expense, const Money(300, Currency.usd));
  });

  test('monthRange handles December', () {
    final r = monthRange(DateTime(2026, 12, 20));
    expect(r.from, DateTime(2026, 12));
    expect(r.to, DateTime(2027));
  });

  test('parseAmount accepts positive amounts only', () {
    expect(
      parseAmount('150.50', Currency.hnl),
      const Money(15050, Currency.hnl),
    );
    expect(parseAmount('0', Currency.hnl), isNull);
    expect(parseAmount('-5', Currency.hnl), isNull);
    expect(parseAmount('abc', Currency.hnl), isNull);
    expect(parseAmount('1.999', Currency.hnl), isNull);
  });

  test('uuidV4 is RFC 4122 v4 and unique', () {
    final re = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    final ids = List.generate(1000, (_) => uuidV4());
    expect(ids.every(re.hasMatch), isTrue);
    expect(ids.toSet(), hasLength(1000));
  });

  test('monthsWithData keeps distinct months, newest first', () {
    expect(
      monthsWithData([
        DateTime(2026, 12, 20),
        DateTime(2026, 11, 2),
        DateTime(2026, 12, 5),
        DateTime(2025, 12, 31),
      ]),
      [DateTime(2026, 12), DateTime(2026, 11), DateTime(2025, 12)],
    );
    expect(monthsWithData(const []), isEmpty);
  });
}
