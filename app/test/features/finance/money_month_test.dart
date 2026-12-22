import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/money_month.dart';
import 'package:ordo/features/finance/domain/month_insights.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';

Transaction _salary(
  DateTime at, {
  String name = 'Salario',
  TransactionStatus status = TransactionStatus.confirmed,
  LoanRole? loan,
}) => Transaction(
  id: 's$at',
  userId: 'u',
  direction: TransactionDirection.income,
  amount: const Money(3400000, Currency.hnl),
  occurredAt: at,
  source: TransactionSource.manual,
  status: status,
  merchant: name,
  loan: loan,
  counterparty: loan == null ? null : 'Carlos',
);

String _day(DateTime d) => '${d.year}-${d.month}-${d.day}';
String _of(MoneyMonth m) => '${m.month.month}: ${_day(m.from)} ${_day(m.to)}';

void main() {
  final nov30 = _salary(DateTime(2026, 11, 30, 12));

  test('without salaries, months are the calendar', () {
    final m = MoneyMonths.of(const [], DateTime(2026, 12, 22));
    expect(_of(m.current), '12: 2026-12-1 2027-1-1');
    expect(m.current.paid, isFalse);
    expect(_of(m.previous(m.current)), '11: 2026-11-1 2026-12-1');
  });

  test('a salary on Nov 30 is for December, and Nov ends there', () {
    final m = MoneyMonths.of([nov30], DateTime(2026, 12, 22));
    expect(_of(m.current), '12: 2026-11-30 2027-1-1');
    expect(m.current.paid, isTrue);
    expect(_of(m.at(DateTime(2026, 11, 29, 23))), '11: 2026-11-1 2026-11-30');
    expect(_of(m.at(DateTime(2027, 1, 5))), '1: 2027-1-1 2027-2-1');
  });

  for (final day in [20, 25, 30]) {
    test('a salary on Dec $day closes December and starts January', () {
      final pay = DateTime(2026, 12, day, 15);
      final m = MoneyMonths.of([_salary(pay), nov30], pay);
      expect(_of(m.current), '1: 2026-12-$day 2027-2-1');
      expect(_of(m.previous(m.current)), '12: 2026-11-30 2026-12-$day');
      // The next year starts with it.
      expect(m.named(DateTime(2027)).from, DateTime(2026, 12, day));
    });
  }

  test('a late salary keeps the month open until it comes', () {
    final late = MoneyMonths.of([nov30], DateTime(2027, 1, 4));
    expect(_of(late.current), '12: 2026-11-30 2027-1-5');
    final paid = MoneyMonths.of([
      nov30,
      _salary(DateTime(2027, 1, 5)),
    ], DateTime(2027, 1, 5));
    expect(_of(paid.current), '1: 2027-1-5 2027-2-1');
    expect(_of(paid.previous(paid.current)), '12: 2026-11-30 2027-1-5');
  });

  test('a month without a salary falls back to the calendar', () {
    final m = MoneyMonths.of([
      nov30,
      _salary(DateTime(2027, 2)),
    ], DateTime(2027, 2, 3));
    expect(_of(m.named(DateTime(2026, 12))), '12: 2026-11-30 2027-1-1');
    expect(_of(m.named(DateTime(2027))), '1: 2027-1-1 2027-2-1');
    expect(m.named(DateTime(2027)).paid, isFalse);
    expect(_of(m.current), '2: 2027-2-1 2027-3-1');

    final waiting = MoneyMonths.of([nov30], DateTime(2027, 1, 16));
    expect(_of(waiting.current), '1: 2027-1-1 2027-2-1');
  });

  test('a repeated or fortnightly salary does not start another month', () {
    final m = MoneyMonths.of([
      nov30,
      _salary(DateTime(2026, 12, 15)),
      _salary(DateTime(2026, 12, 30)),
      _salary(DateTime(2027)),
    ], DateTime(2027, 1, 2));
    expect(_of(m.named(DateTime(2026, 12))), '12: 2026-11-30 2026-12-30');
    expect(_of(m.current), '1: 2026-12-30 2027-2-1');
  });

  test('only a confirmed salary up to today counts', () {
    final now = DateTime(2026, 12, 22);
    final m = MoneyMonths.of([
      _salary(DateTime(2026, 12, 21), status: TransactionStatus.pendingReview),
      _salary(DateTime(2026, 12, 21), name: 'Cortesía Jesé'),
      _salary(DateTime(2026, 12, 21), loan: LoanRole.repaid),
      _salary(DateTime(2026, 12, 23)),
    ], now);
    expect(m, MoneyMonths.calendar(now));
    expect(isSalaryName('Salario MindsetGX'), isTrue);
    expect(isSalaryName('PLANILLA DIC'), isTrue);
    expect(isSalaryName('Asalariados'), isFalse);
    // The extra ones of June and December are not the month's.
    expect(isSalaryName('Décimo tercer salario'), isFalse);
    expect(isSalaryName('Aguinaldo'), isFalse);
  });

  test('every day belongs to one month, and months follow each other', () {
    final m = MoneyMonths.of([
      nov30,
      _salary(DateTime(2026, 12, 20)),
      _salary(DateTime(2027, 2, 3)),
      _salary(DateTime(2027, 5, 28)),
    ], DateTime(2027, 6, 10));
    var month = m.at(DateTime(2026, 9));
    for (var i = 0; i < 14; i++) {
      final next = m.at(month.to);
      expect(next.from, month.to);
      expect(next.month, DateTime(month.month.year, month.month.month + 1));
      expect(m.named(month.month), month);
      month = next;
    }
  });

  test('each month gets one share of a purchase in installments', () {
    final purchase = Transaction(
      id: 'p',
      userId: 'u',
      direction: TransactionDirection.expense,
      amount: const Money(300000, Currency.hnl),
      occurredAt: DateTime(2026, 11, 25),
      source: TransactionSource.manual,
      status: TransactionStatus.confirmed,
      installments: 3,
    );
    final m = MoneyMonths.of([
      nov30,
      _salary(DateTime(2026, 12, 20)),
    ], DateTime(2026, 12, 22));
    final shares = [
      for (final month in [
        DateTime(2026, 11),
        DateTime(2026, 12),
        DateTime(2027),
        DateTime(2027, 2),
        DateTime(2027, 3),
      ])
        ...spreadInstallments([purchase], month, period: m.named(month)),
    ];
    expect([for (final s in shares) s.id], ['p#1', 'p#2', 'p#3']);
    // December ended before the 25th.
    expect(shares.first.occurredAt, DateTime(2026, 12, 19));
    expect(shares[1].occurredAt, DateTime(2027, 1, 25));
  });

  test('the days of the month count from the salary', () {
    final m = MoneyMonths.of([nov30], DateTime(2026, 12, 2));
    final insights = computeInsights(
      month: DateTime(2026, 12),
      period: m.current,
      now: DateTime(2026, 12, 2, 9),
      currency: Currency.hnl,
      transactions: [
        nov30,
        Transaction(
          id: 'e',
          userId: 'u',
          direction: TransactionDirection.expense,
          amount: const Money(5000, Currency.hnl),
          occurredAt: DateTime(2026, 12, 1, 20),
          source: TransactionSource.manual,
          status: TransactionStatus.confirmed,
        ),
      ],
      previous: const [],
    );
    expect(insights.income.minorUnits, 3400000);
    expect(insights.daysInMonth, 32);
    expect(insights.daysElapsed, 3);
    expect(insights.dailyExpense.take(3), [0, 5000, 0]);
  });
}
