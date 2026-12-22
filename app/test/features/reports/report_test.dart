import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/reports/domain/report.dart';
import 'package:ordo/features/reports/domain/report_period.dart';

const TransactionDirection _e = TransactionDirection.expense;
const TransactionDirection _i = TransactionDirection.income;
const TransactionDirection _t = TransactionDirection.transfer;

var _n = 0;
Transaction _tx(
  TransactionDirection d,
  int minor,
  DateTime at, {
  String? merchant,
  String? account = 'debit',
  String? to,
  String? category,
  int? installments,
  LoanRole? loan,
  String? ref,
  Currency currency = Currency.hnl,
  TransactionStatus status = TransactionStatus.confirmed,
}) => Transaction(
  id: 't${_n++}',
  userId: 'u',
  direction: d,
  amount: Money(minor, currency),
  occurredAt: at,
  source: TransactionSource.manual,
  status: status,
  merchant: merchant,
  accountId: account,
  toAccountId: to,
  categoryId: category,
  installments: installments,
  loan: loan,
  counterparty: loan == null ? null : 'Ana',
  externalRef: ref,
);

Account _account(String id, AccountKind kind) =>
    Account(id: id, name: id, kind: kind, currency: Currency.hnl);

final List<Account> _accounts = [
  _account('debit', AccountKind.debit),
  _account('save', AccountKind.savings),
  _account('card', AccountKind.credit),
];

Report _build(
  List<Transaction> txs, {
  ReportSpan span = ReportSpan.month,
  DateTime? day,
  DateTime? now,
  List<RecurringPayment> recurring = const [],
}) {
  final today = now ?? DateTime(2026, 12, 22, 13);
  return buildReport(
    period: ReportPeriod.of(span, day ?? today),
    now: today,
    currency: Currency.hnl,
    transactions: txs,
    accounts: _accounts,
    recurring: recurring,
    categories: const [
      Category(id: 'food', name: 'Comida', icon: 'tag', isDefault: true),
    ],
  );
}

void main() {
  group('ReportPeriod', () {
    test('contains its day and knows its neighbours', () {
      final q = ReportPeriod.of(ReportSpan.quarter, DateTime(2026, 12, 22));
      expect((q.from, q.to), (DateTime(2026, 10), DateTime(2027)));
      expect(q.next.from, DateTime(2027));
      expect(q.previous.from, DateTime(2026, 7));
      final w = ReportPeriod.of(ReportSpan.week, DateTime(2026, 12, 22));
      expect((w.from, w.to), (DateTime(2026, 12, 21), DateTime(2026, 12, 28)));
      final y = ReportPeriod.of(ReportSpan.year, DateTime(2028, 2, 29));
      expect(y.days, 366);
      expect(y.months, hasLength(12));
    });
  });

  test('records that start late never make a comparison or a low average', () {
    // The real case: a salary the day before the first full month.
    final txs = [
      _tx(_i, 3400000, DateTime(2026, 11, 30, 12)),
      _tx(_e, 220000, DateTime(2026, 12)),
      _tx(_i, 100000, DateTime(2026, 12, 5)),
    ];
    final month = _build(txs);
    expect(month.comparison, isNull);
    expect(month.coveredDays, 22);
    expect(month.dailyAverage.minorUnits, 10000);
    final early = month.findings.first;
    expect(early.kind, FindingKind.incomeJustBefore);
    expect(early.day, DateTime(2026, 11, 30));

    final year = _build(txs, span: ReportSpan.year);
    expect(year.startsLate, isTrue);
    expect(year.coveredDays, 23);
    expect(year.projectedExpense, isNull);
    expect(year.monthlyAverage, isNull);
    expect(
      [
        for (final m in year.months.skip(9)) m.coverage,
      ],
      [Coverage.none, Coverage.partial, Coverage.partial],
    );
  });

  test('a running month is compared up to the same day', () {
    final r = _build([
      _tx(_e, 1, DateTime(2026, 10, 31)),
      _tx(_e, 100000, DateTime(2026, 11, 10)),
      _tx(_e, 900000, DateTime(2026, 11, 28)),
      _tx(_e, 150000, DateTime(2026, 12, 10)),
    ]);
    expect(r.comparison!.days, 22);
    expect(r.comparison!.expense.minorUnits, 100000);
    expect(r.expenseChangePct, 50);
  });

  test('transfers and loans stay out of income and spending', () {
    final r = _build([
      _tx(_i, 1000000, DateTime(2026, 12)),
      _tx(_e, 200000, DateTime(2026, 12, 2)),
      _tx(_t, 300000, DateTime(2026, 12, 3), to: 'save'),
      _tx(_t, 50000, DateTime(2026, 12, 4), account: 'save', to: 'debit'),
      _tx(_t, 70000, DateTime(2026, 12, 4), to: 'card'),
      _tx(_e, 400000, DateTime(2026, 12, 5), loan: LoanRole.lent),
      // An old debt written down: nothing left an account.
      _tx(
        _e,
        9000000,
        DateTime(2026, 12, 5),
        loan: LoanRole.lent,
        account: null,
      ),
      _tx(_i, 100000, DateTime(2026, 12, 6), loan: LoanRole.repaid),
      _tx(_e, 5, DateTime(2026, 12, 6), currency: Currency.usd),
      _tx(
        _e,
        5,
        DateTime(2026, 12, 6),
        status: TransactionStatus.pendingReview,
      ),
    ]);
    expect(r.income.minorUnits, 1000000);
    expect(r.expense.minorUnits, 200000);
    expect(r.savingsRatePct, 80);
    expect(r.other.saved.minorUnits, 300000);
    expect(r.other.withdrawn.minorUnits, 50000);
    expect(r.other.cardPaid.minorUnits, 70000);
    expect(r.other.lent.minorUnits, 400000);
    expect(r.other.repaid.minorUnits, 100000);
    expect(r.otherCurrencyCount, 1);
  });

  test('installments count by their shares, under one name', () {
    final r = _build(
      [
        _tx(
          _e,
          760000,
          DateTime(2026, 9, 10),
          merchant: 'Clínica',
          installments: 3,
        ),
      ],
      span: ReportSpan.year,
    );
    expect(r.expense.minorUnits, 760000);
    expect(r.merchants.single.label, 'Clínica');
    expect(r.merchants.single.count, 3);
    expect(r.byNature[SpendNature.installment]!.minorUnits, 760000);
    expect(r.months[8].expense.isZero, isTrue);
    expect(r.months[9].expense.minorUnits, 253334);
  });

  test('projection adds the variable pace and the fixed payments to come', () {
    RecurringPayment fixed(String id, String name, int day) => RecurringPayment(
      id: id,
      name: name,
      direction: _e,
      amount: const Money(50000, Currency.hnl),
      dayOfMonth: day,
      active: true,
    );
    final recurring = [fixed('a', 'Netflix', 5), fixed('b', 'Internet', 28)];
    final r = _build([
      _tx(_e, 220000, DateTime(2026, 12)),
      _tx(_e, 50000, DateTime(2026, 12, 5), merchant: 'NETFLIX'),
    ], recurring: recurring);
    expect(r.byNature[SpendNature.fixed]!.minorUnits, 50000);
    // 2,700 so far, 100 a day for 9 days, and Internet on the 28th.
    expect(r.projectedExpense!.minorUnits, 270000 + 90000 + 50000);
    final early = _build(
      [_tx(_e, 220000, DateTime(2026, 12))],
      now: DateTime(2026, 12, 3),
    );
    expect(early.projectedExpense, isNull);
  });

  test('finds the expensive weekday only with enough weeks', () {
    final txs = [
      for (final d in [5, 12, 19]) _tx(_e, 100000, DateTime(2026, 12, d)),
      _tx(_e, 10000, DateTime(2026, 12)),
    ];
    final r = _build(txs);
    expect(r.weekdays![5].minorUnits, 100000);
    final f = r.findings.firstWhere((f) => f.kind == FindingKind.weekday);
    expect(f.weekday, DateTime.saturday);
    expect(_build(txs, now: DateTime(2026, 12, 20)).weekdays, isNull);
  });

  test('one big purchase does not make a habit of its weekday', () {
    final r = _build([
      _tx(_e, 850000, DateTime(2026, 12, 4)),
      for (var d = 1; d <= 22; d++) _tx(_e, 10000, DateTime(2026, 12, d)),
    ]);
    expect(r.findings.map((f) => f.kind), isNot(contains(FindingKind.weekday)));
  });

  test('days without spending only count while there are records', () {
    final r = _build([
      _tx(_e, 100, DateTime(2026, 12, 10)),
      _tx(_e, 100, DateTime(2026, 12, 14)),
    ], now: DateTime(2026, 12, 15));
    expect(r.coveredDays, 6);
    expect(r.noSpendDays, 4);
    expect(r.longestNoSpend, 3);
  });

  test('nothing recorded is empty, not zero averages by division', () {
    final r = _build(const [], span: ReportSpan.year);
    expect(r.isEmpty, isTrue);
    expect(r.dailyAverage.isZero, isTrue);
    expect(r.savingsRatePct, isNull);
  });
}
