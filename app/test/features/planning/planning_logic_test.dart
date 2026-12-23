import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/money_month.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';

int _n = 0;

Transaction _tx(
  TransactionDirection d,
  int minor,
  DateTime at, {
  String? account,
  String? to,
  String? category,
  int? installments,
  String? merchant,
}) => Transaction(
  id: 't${_n++}',
  userId: 'u',
  direction: d,
  amount: Money(minor, Currency.hnl),
  occurredAt: at,
  source: TransactionSource.manual,
  status: TransactionStatus.confirmed,
  accountId: account,
  toAccountId: to,
  categoryId: category,
  installments: installments,
  merchant: merchant,
);

Account _card({int? pay = 24, int? close = 5}) => Account(
  id: 'c',
  name: 'Crédito',
  kind: AccountKind.credit,
  currency: Currency.hnl,
  paymentDay: pay,
  statementDay: close,
);

void main() {
  const exp = TransactionDirection.expense;
  const inc = TransactionDirection.income;

  group('cardCycle', () {
    test('before the due date it is the last statement', () {
      final c = cardCycle(_card(), DateTime(2026, 12, 20))!;
      expect(c.lastClose, DateTime(2026, 12, 5));
      expect(c.due, DateTime(2026, 12, 24));
      expect(c.daysLeft(DateTime(2026, 12, 20)), 4);
    });

    test('after paying day it moves to the next statement', () {
      final c = cardCycle(_card(), DateTime(2026, 12, 26))!;
      expect(c.due, DateTime(2027, 1, 24));
    });

    test('before the close it is the previous statement', () {
      final c = cardCycle(_card(close: 28, pay: 15), DateTime(2026, 12, 10))!;
      expect(c.lastClose, DateTime(2026, 11, 28));
      expect(c.due, DateTime(2026, 12, 15));
    });

    test('without close day it is the next payment day', () {
      final c = cardCycle(_card(close: null), DateTime(2026, 2, 27))!;
      expect(
        cardCycle(_card(close: null, pay: 31), DateTime(2026, 2, 3))!.due,
        DateTime(2026, 2, 28),
      );
      expect(c.due, DateTime(2026, 3, 24));
    });

    test('no payment day, no cycle', () {
      expect(cardCycle(_card(pay: null), DateTime(2026, 12)), isNull);
    });
  });

  test('spendByCategory skips transfers, loans and installments', () {
    final m = spendByCategory([
      _tx(exp, 100, DateTime(2026, 12), category: 'food'),
      _tx(exp, 50, DateTime(2026, 12, 2), category: 'food'),
      _tx(exp, 70, DateTime(2026, 12, 2)),
      _tx(exp, 999, DateTime(2026, 12, 2), category: 'food', installments: 3),
      _tx(inc, 500, DateTime(2026, 12, 2), category: 'food'),
    ], Currency.hnl);
    expect(m, {'food': 150, null: 70});
  });

  test('noSpendStreak counts back from today or yesterday', () {
    final txs = [_tx(exp, 100, DateTime(2026, 12, 15, 10))];
    expect(noSpendStreak(txs, DateTime(2026, 12, 20)), 5);
    expect(
      noSpendStreak([
        ...txs,
        _tx(exp, 1, DateTime(2026, 12, 12)),
      ], DateTime(2026, 12, 15, 20)),
      2,
    );
    expect(
      noSpendStreak([
        ...txs,
        _tx(exp, 1, DateTime(2026, 12, 18)),
      ], DateTime(2026, 12, 18, 22)),
      2,
    );
  });

  group('challenges', () {
    final today = DateTime(2026, 12, 20);

    test('periods', () {
      final calendar = MoneyMonths.calendar(today);
      expect(
        Challenge.noCardWeek.lastFinished(calendar),
        DateTime(2026, 12, 7),
      );
      expect(Challenge.save10.lastFinished(calendar), DateTime(2026, 11));

      // The salary of Dec 30 closed December.
      final payday = DateTime(2026, 12, 30);
      final paid = MoneyMonths.of([
        _tx(TransactionDirection.income, 1, payday, merchant: 'Salario'),
      ], payday);
      expect(Challenge.save10.lastFinished(paid), DateTime(2026, 12));
    });

    ChallengeProgress run(
      Challenge c,
      List<Transaction> txs, {
      Map<String, int> budgets = const {},
    }) => challengeProgress(
      c,
      today: today,
      periodTxs: txs,
      creditIds: {'c'},
      savingsIds: {'s'},
      budgets: budgets,
    );

    test('a card expense fails the week', () {
      expect(run(Challenge.noCardWeek, []).value, 7);
      expect(
        run(Challenge.noCardWeek, [_tx(exp, 1, today, account: 'c')]).failed,
        isTrue,
      );
    });

    test('save 10 % and savings deposits', () {
      final txs = [
        _tx(inc, 1000, DateTime(2026, 12)),
        _tx(exp, 850, DateTime(2026, 12, 2)),
        _tx(
          TransactionDirection.transfer,
          10,
          DateTime(2026, 12, 3),
          account: 'd',
          to: 's',
        ),
      ];
      expect(run(Challenge.save10, txs).value, 15);
      expect(run(Challenge.save10, txs).met, isTrue);
      expect(run(Challenge.savings4, txs).value, 1);
    });

    test('budgets', () {
      final txs = [_tx(exp, 600, DateTime(2026, 12, 2), category: 'food')];
      expect(
        run(Challenge.underBudget, txs, budgets: {'food': 500}).failed,
        isTrue,
      );
      expect(
        run(Challenge.underBudget, txs, budgets: {'food': 700}).met,
        isTrue,
      );
      expect(run(Challenge.underBudget, txs).failed, isTrue);
    });
  });

  test('recurring payment dates', () {
    const r = RecurringPayment(
      id: 'r',
      name: 'Netflix',
      direction: exp,
      amount: Money(100, Currency.hnl),
      dayOfMonth: 31,
      active: true,
    );
    expect(r.nextDue(DateTime(2026, 2, 10)), DateTime(2026, 2, 28));
    expect(r.nextDue(DateTime(2026, 12, 31)), DateTime(2026, 12, 31));
    expect(r.refFor(DateTime(2026, 3)), 'recurring:r:2026-03');
  });

  group('when the savings reach a goal', () {
    final today = DateTime(2026, 12, 20);
    Transaction move(int daysAgo, int minor, {bool out = false}) => Transaction(
      id: '$daysAgo-$minor',
      userId: 'u',
      direction: TransactionDirection.transfer,
      amount: Money(minor, Currency.hnl),
      occurredAt: today.subtract(Duration(days: daysAgo)),
      source: TransactionSource.manual,
      status: TransactionStatus.confirmed,
      accountId: out ? 'savings' : 'debit',
      toAccountId: out ? 'debit' : 'savings',
    );
    DateTime? at(List<Transaction> txs, {int saved = 0}) => reachesTarget(
      target: const Money(120000, Currency.hnl),
      saved: Money(saved, Currency.hnl),
      accountIds: const {'savings'},
      transactions: txs,
      today: today,
    );

    test('keeps the pace, less what was taken out', () {
      final txs = [
        move(80, 40000),
        move(50, 30000),
        move(10, 10000, out: true),
      ];
      // 60,000 in the 80 days known: 120,000 more take 160.
      expect(at(txs), DateTime(2027, 5));
      expect(at(txs, saved: 60000), DateTime(2027, 3));
    });

    test('savings that just began are spread over all that is known', () {
      final lunch = Transaction(
        id: 'lunch',
        userId: 'u',
        direction: TransactionDirection.expense,
        amount: const Money(500, Currency.usd),
        occurredAt: today.subtract(const Duration(days: 60)),
        source: TransactionSource.manual,
        status: TransactionStatus.confirmed,
        accountId: 'card',
      );
      // 60,000 in 60 days: 120,000 more take 120.
      expect(at([lunch, move(10, 60000)]), DateTime(2027, 4));
    });

    test('says nothing without a pace', () {
      expect(at([]), isNull);
      expect(at([move(10, 40000)]), isNull);
      expect(at([move(80, 100), move(40, 5000, out: true)]), isNull);
      expect(at([move(80, 1)]), isNull);
      expect(at([move(200, 90000)]), isNull);
      expect(at([move(80, 40000)], saved: 120000), isNull);
    });
  });

  test('monthlyToReach rounds up', () {
    expect(
      monthlyToReach(
        const Money(1000, Currency.hnl),
        const Money(1, Currency.hnl),
        DateTime(2027, 3),
        DateTime(2026, 12, 20),
      )!.minorUnits,
      333,
    );
  });
}
