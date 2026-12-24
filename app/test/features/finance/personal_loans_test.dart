import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/finance/domain/personal_loans.dart';

int _n = 0;

Transaction _tx(
  TransactionDirection d,
  int minor, {
  LoanRole? loan,
  String? who,
  int day = 1,
  int month = 12,
  TransactionStatus status = TransactionStatus.confirmed,
}) => Transaction(
  id: 't${_n++}',
  userId: 'u',
  direction: d,
  amount: Money(minor, Currency.hnl),
  occurredAt: DateTime(2026, month, day),
  source: TransactionSource.manual,
  status: status,
  loan: loan,
  counterparty: who,
);

void main() {
  const exp = TransactionDirection.expense;
  const inc = TransactionDirection.income;

  test('loans are left out of the month totals', () {
    final t = summarize([
      _tx(exp, 1000),
      _tx(exp, 296000, loan: LoanRole.lent, who: 'Ana'),
      _tx(inc, 300000, loan: LoanRole.repaid, who: 'Ana'),
      _tx(inc, 5000),
    ])[Currency.hnl]!;
    expect(t.expense.minorUnits, 1000);
    expect(t.income.minorUnits, 5000);
  });

  test('what each person owes, matching names loosely', () {
    final loans = personalLoans([
      _tx(exp, 296000, loan: LoanRole.lent, who: 'Andrés', day: 10),
      _tx(inc, 100000, loan: LoanRole.repaid, who: 'andres ', day: 12),
      _tx(exp, 50000, loan: LoanRole.lent, who: 'Ana', day: 3),
      _tx(inc, 50000, loan: LoanRole.repaid, who: 'Ana', day: 4),
      _tx(
        exp,
        999,
        loan: LoanRole.lent,
        who: 'Luis',
        status: TransactionStatus.pendingReview,
      ),
    ]);
    expect(loans.map((l) => l.person), ['Andrés', 'Ana']);
    expect(loans.first.pending.minorUnits, 196000);
    expect(loans.first.lastAt, DateTime(2026, 12, 12));
    expect(loans.last.isSettled, isTrue);
  });

  test('a loan needs the right direction and a person', () {
    expect(
      () => _tx(inc, 1, loan: LoanRole.lent, who: 'Ana'),
      throwsArgumentError,
    );
    expect(() => _tx(exp, 1, loan: LoanRole.lent), throwsArgumentError);
  });

  group('in a month that started on December 24', () {
    final from = DateTime(2026, 12, 24);
    Transaction lent(int minor, int day, {int month = 12}) => _tx(
      exp,
      minor,
      loan: LoanRole.lent,
      who: 'Ana',
      day: day,
      month: month,
    );
    Transaction repaid(int minor, int day, {int month = 12}) => _tx(
      inc,
      minor,
      loan: LoanRole.repaid,
      who: 'Ana',
      day: day,
      month: month,
    );
    ({List<PersonalLoan> current, List<PersonalLoan> past}) split(
      List<Transaction> txs,
    ) => splitSettledLoans(personalLoans(txs), from);

    test('a loan paid back before is past, also when overpaid', () {
      for (final back in [1000, 1200]) {
        final s = split([lent(1000, 3), repaid(back, 20)]);
        expect(s.current, isEmpty);
        expect(s.past.single.isSettled, isTrue);
      }
    });

    test('a loan still owed stays, however old', () {
      final s = split([lent(1000, 1, month: 3), repaid(400, 20)]);
      expect(s.current.single.pending.minorUnits, 600);
      expect(s.current.single.movements, hasLength(2));
      expect(s.past, isEmpty);
    });

    test('a loan paid back on the first day or later stays', () {
      for (final day in [24, 28]) {
        final s = split([lent(1000, 3), repaid(1000, day)]);
        expect(s.current.single.isSettled, isTrue);
        expect(s.past, isEmpty);
      }
    });

    test('a new loan leaves out what was paid back before', () {
      final s = split([lent(1000, 3), repaid(1000, 9), lent(500, 26)]);
      expect(s.current.single.lent.minorUnits, 500);
      expect(s.current.single.repaid.minorUnits, 0);
      expect(s.current.single.pending.minorUnits, 500);
      expect(s.current.single.movements, hasLength(1));
      expect(s.past.single.lent.minorUnits, 1000);
      expect(s.past.single.movements, hasLength(2));
    });

    test('what was overpaid still counts for a new loan', () {
      final txs = [lent(1000, 3), repaid(1200, 9), lent(500, 26)];
      final s = split(txs);
      expect(s.current.single.credit, 200);
      expect(
        s.current.single.pending,
        personalLoans(txs).single.pending,
      );
      expect(s.current.single.pending.minorUnits, 300);
    });

    test('money that came back late is shown with its loan', () {
      final s = split([lent(1000, 3), repaid(1000, 9), repaid(50, 26)]);
      expect(s.current.single.lent.minorUnits, 1000);
      expect(s.current.single.movements, hasLength(3));
      expect(s.past, isEmpty);
    });
  });
}
