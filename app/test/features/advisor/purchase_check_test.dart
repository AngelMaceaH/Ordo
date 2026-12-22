import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/advisor/domain/purchase_check.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';

Money l(int lempiras) => Money(lempiras * 100, Currency.hnl);

void main() {
  final today = DateTime(2026, 12, 22, 15);

  DueItem due(int day, int amount, {bool income = false, int month = 12}) =>
      DueItem(
        kind: DueKind.recurring,
        label: 'x',
        due: DateTime(2026, month, day),
        amount: l(amount),
        income: income,
      );

  MoneyOutlook outlook({
    int available = 10000,
    int pending = 0,
    List<DueItem> dues = const [],
    int everyday = 0,
    int goals = 0,
    Set<DataGap> gaps = const {},
    List<DueItem> monthly = const [],
  }) => MoneyOutlook(
    today: today,
    available: l(available),
    pendingExpenses: l(pending),
    dues: dues,
    everydayPerMonth: l(everyday),
    goalsPerMonth: l(goals),
    budgets: const [],
    gaps: gaps,
    monthly: monthly,
  );

  test('yes when it fits, up to the last lempira', () {
    expect(checkPurchase(l(10000), outlook()).verdict, Verdict.yes);
    expect(checkPurchase(l(10001), outlook()).verdict, Verdict.no);
  });

  test('payments ahead are not spending money', () {
    // The card's payment on January 4.
    final o = outlook(dues: [due(35, 8000)]);
    final c = checkPurchase(l(3000), o);
    expect(c.canSpend, l(2000));
    expect(c.verdict, Verdict.no);
  });

  test('income only helps with what comes after it', () {
    final o = outlook(
      available: 5000,
      dues: [due(24, 4000), due(28, 20000, income: true), due(30, 6000)],
    );
    expect(o.lowestFrom(0), l(1000));
    final c = checkPurchase(l(3000), o);
    expect(c.verdict, Verdict.wait);
    expect(c.waitUntil, DateTime(2026, 12, 28));
  });

  test('payday does not help when a later payment takes it', () {
    final o = outlook(
      available: 1000,
      dues: [due(28, 20000, income: true), due(35, 19000)],
    );
    expect(checkPurchase(l(3000), o).verdict, Verdict.no);
  });

  test("a payment on payday is covered by today's money", () {
    final o = outlook(
      dues: [due(28, 9000), due(28, 20000, income: true)],
    );
    expect(o.lowestFrom(0), l(1000));
  });

  test('income of today counts', () {
    final o = outlook(available: 0, dues: [due(22, 5000, income: true)]);
    expect(checkPurchase(l(4000), o).verdict, Verdict.yes);
  });

  test('usual spending and pending expenses are set aside', () {
    final o = outlook(everyday: 3000, pending: 500);
    expect(o.lowestFrom(0), l(10000 - 500 - 3100));
  });

  test('touching what the goals need is a wait', () {
    final c = checkPurchase(l(9000), outlook(goals: 2000));
    expect(c.verdict, Verdict.wait);
    expect(c.touchesGoals, isTrue);
    expect(c.waitUntil, isNull);
  });

  test('unknown in another currency or without accounts', () {
    expect(
      checkPurchase(const Money(100, Currency.usd), outlook()).verdict,
      Verdict.unknown,
    );
    expect(
      checkPurchase(
        l(1),
        outlook(gaps: {DataGap.noSpendableAccount}),
      ).verdict,
      Verdict.unknown,
    );
  });

  group('outlook', () {
    Account account(String id, AccountKind kind, {Money? balance}) => Account(
      id: id,
      name: id,
      kind: kind,
      currency: Currency.hnl,
      balance: balance,
      balanceAt: balance == null ? null : DateTime(2026, 12, 20),
    );

    MoneyOutlook build({
      List<Transaction> txs = const [],
      Money? spend,
    }) => moneyOutlook(
      today: today,
      currency: Currency.hnl,
      accounts: [
        account('debit', AccountKind.debit, balance: l(100)),
        account('cash', AccountKind.cash),
        account('savings', AccountKind.savings, balance: l(5000)),
        account('coop', AccountKind.contribution, balance: l(7000)),
      ],
      balances: {
        'debit': l(100),
        'cash': l(22),
        'savings': l(5000),
        'coop': l(7000),
      },
      dues: const [],
      recentTxs: txs,
      monthlySpend: spend,
      recurringExpenses: l(400),
      hasRecurringIncome: true,
      goalsPerMonth: l(0),
      budgets: const [],
    );

    test('savings and contributions stay out', () {
      expect(build().available, l(122));
    });

    test('recurring payments are not counted twice', () {
      expect(build(spend: l(1000)).everydayPerMonth, l(600));
      expect(build(spend: l(100)).everydayPerMonth, l(0));
    });

    test('says what is missing', () {
      final o = build(
        txs: [
          Transaction(
            id: 't',
            userId: 'u',
            direction: TransactionDirection.expense,
            amount: l(50),
            occurredAt: DateTime(2026, 12, 21),
            source: TransactionSource.email,
            status: TransactionStatus.pendingReview,
          ),
        ],
      );
      expect(o.pendingExpenses, l(50));
      expect(o.gaps, {
        DataGap.balanceNotSet,
        DataGap.pendingReview,
        DataGap.noSpendingHistory,
      });
    });
  });

  group('for a later day', () {
    // L 34,000 on the 1st, L 4,000 of payments on the 15th and L 20,000 of
    // usual spending: L 10,000 left each month, give or take a day.
    final salary = due(1, 34000, income: true, month: 13);
    final rent = due(15, 4000, month: 13);
    final o = outlook(
      available: 15000,
      dues: [salary, rent],
      everyday: 20000,
      monthly: [salary, rent],
    );

    test('counts the months in between', () {
      final c = checkPurchase(l(200000), o, on: DateTime(2027, 4));
      expect(c.verdict, Verdict.no);
      expect(c.on, DateTime(2027, 4));
      // Lowest right before May's salary, 130 days ahead: 4 salaries in and
      // 4 payments out by then.
      expect(c.canSpend, l(15000 + 4 * 34000 - 4 * 4000) - spent(20000, 130));
      final reached = c.reachedIn!;
      expect(
        MoneyForecast(o).canSpendOn(reached).minorUnits,
        greaterThanOrEqualTo(l(200000).minorUnits),
      );
      expect(
        MoneyForecast(
          o,
        ).canSpendOn(DateTime(reached.year, reached.month - 1)).minorUnits,
        lessThan(l(200000).minorUnits),
      );
    });

    test('fits later what does not fit today', () {
      expect(checkPurchase(l(30000), o).verdict, Verdict.no);
      final c = checkPurchase(l(30000), o, on: DateTime(2027, 5));
      expect(c.verdict, Verdict.yes);
    });

    test('goals keep their part of every month', () {
      final saving = outlook(
        available: 15000,
        dues: [salary, rent],
        everyday: 20000,
        monthly: [salary, rent],
        goals: 9000,
      );
      final c = checkPurchase(l(30000), saving, on: DateTime(2027, 5));
      expect(c.verdict, Verdict.wait);
      expect(c.touchesGoals, isTrue);
    });

    test('an income already received this month still repeats', () {
      // Today's salary is in the balance, so it is not due any more.
      final paid = due(22, 34000, income: true);
      final f = MoneyForecast(outlook(monthly: [paid]));
      expect(f.canSpendOn(DateTime(2027, 1, 2)), l(10000));
      expect(f.canSpendOn(DateTime(2027, 1, 22)), l(44000));
    });

    test('says no month without a fixed income', () {
      final c = checkPurchase(
        l(20000),
        outlook(gaps: {DataGap.noRecurringIncome}),
      );
      expect(c.reachedIn, isNull);
    });
  });
}

/// Usual spending of [days] days at [perMonth].
Money spent(int perMonth, int days) =>
    Money(perMonth * 100 * days ~/ 30, Currency.hnl);
