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
  TransactionStatus status = TransactionStatus.confirmed,
}) => Transaction(
  id: 't${_n++}',
  userId: 'u',
  direction: d,
  amount: Money(minor, Currency.hnl),
  occurredAt: DateTime(2026, 12, day),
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
}
