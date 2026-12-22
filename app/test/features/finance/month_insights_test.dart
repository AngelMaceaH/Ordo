import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_insights.dart';

var _n = 0;
Transaction _tx(
  TransactionDirection d,
  int minor,
  DateTime at, {
  String? merchant,
  String? account,
  TransactionStatus status = TransactionStatus.confirmed,
  Currency currency = Currency.hnl,
}) => Transaction(
  id: 't${_n++}',
  userId: 'u',
  direction: d,
  amount: Money(minor, currency),
  occurredAt: at,
  source: TransactionSource.email,
  status: status,
  merchant: merchant,
  accountId: account,
);

const TransactionDirection _e = TransactionDirection.expense;
const TransactionDirection _i = TransactionDirection.income;

void main() {
  final dec = DateTime(2026, 12);

  MonthInsights compute(
    List<Transaction> txs, {
    DateTime? now,
    List<Transaction> previous = const [],
  }) => computeInsights(
    month: dec,
    now: now ?? DateTime(2026, 12, 20, 18),
    currency: Currency.hnl,
    transactions: txs,
    previous: previous,
    accountNames: {'bac': 'Crédito 4454'},
  );

  test('totals, savings rate, daily pace and projection', () {
    final ins = compute([
      _tx(_i, 3400000, DateTime(2026, 12, 2)),
      _tx(
        _e,
        500000,
        DateTime(2026, 12, 20),
        merchant: 'UNITEC',
        account: 'bac',
      ),
      _tx(_e, 10600, DateTime(2026, 12, 19), merchant: 'PULPERIA'),
      _tx(_e, 23300, DateTime(2026, 12, 20), merchant: 'PULPERIA'),
      // Ignored: pending, other currency.
      _tx(
        _e,
        999,
        DateTime(2026, 12, 2),
        status: TransactionStatus.pendingReview,
      ),
      _tx(_e, 999, DateTime(2026, 12, 2), currency: Currency.usd),
    ]);

    expect(ins.income, const Money(3400000, Currency.hnl));
    expect(ins.expense, const Money(533900, Currency.hnl));
    expect(ins.net, const Money(2866100, Currency.hnl));
    expect(ins.savingsRatePct, 84);
    expect(ins.count, 4);
    expect(ins.daysInMonth, 31);
    expect(ins.daysElapsed, 20);
    expect(ins.dailyAverage, const Money(26695, Currency.hnl));
    // 533900 * 31 / 20 = 827545
    expect(ins.projectedExpense, const Money(827545, Currency.hnl));
    expect(ins.dailyExpense[19], 523300);
    expect(ins.dailyExpense[18], 10600);
    expect(ins.topMerchants.first.label, 'UNITEC');
    expect(ins.topMerchants[1].label, 'PULPERIA');
    expect(ins.topMerchants[1].count, 2);
    expect(ins.byAccount.map((b) => b.label), ['Crédito 4454', 'Sin cuenta']);
    expect(ins.previousExpense, isNull);
    expect(ins.expenseChangePct, isNull);
  });

  test('past month uses all its days; change vs previous month', () {
    final ins = compute(
      [_tx(_e, 15000, DateTime(2026, 12, 5))],
      now: DateTime(2027, 1, 10),
      previous: [_tx(_e, 10000, DateTime(2026, 11, 5))],
    );
    expect(ins.daysElapsed, 31);
    expect(ins.projectedExpense, ins.expense);
    expect(ins.expenseChangePct, 50);
    expect(ins.savingsRatePct, isNull);
  });

  test('upcoming payments roll to next month and clamp short months', () {
    const loan = Account(
      id: 'l',
      name: 'Préstamo',
      kind: AccountKind.loan,
      currency: Currency.hnl,
      loanInstallment: Money(258637, Currency.hnl),
      paymentDay: 31,
    );
    const early = Account(
      id: 'e',
      name: 'Otro',
      kind: AccountKind.loan,
      currency: Currency.hnl,
      loanInstallment: Money(1000, Currency.hnl),
      paymentDay: 5,
    );
    const none = Account(
      id: 'n',
      name: 'Débito',
      kind: AccountKind.debit,
      currency: Currency.hnl,
    );
    final now = DateTime(2027, 2, 10, 9);
    final list = upcomingPayments([loan, early, none], now);
    expect(list.map((p) => p.account.id), ['l', 'e']);
    expect(list[0].due, DateTime(2027, 2, 28));
    expect(list[0].daysLeft(now), 18);
    expect(list[1].due, DateTime(2027, 3, 5));
  });
}
