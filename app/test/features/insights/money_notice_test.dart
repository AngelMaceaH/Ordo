import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/money_month.dart';
import 'package:ordo/features/insights/domain/money_notice.dart';
import 'package:ordo/features/planning/domain/category_budget.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';

Money _l(int lempiras) => Money(lempiras * 100, Currency.hnl);

var _next = 0;

Transaction _tx(
  DateTime at,
  int lempiras, {
  String? name = 'Pulpería',
  TransactionDirection direction = TransactionDirection.expense,
  TransactionSource source = TransactionSource.email,
  TransactionStatus status = TransactionStatus.confirmed,
  String? account = 'visa',
}) => Transaction(
  id: 't${_next++}',
  userId: 'u',
  direction: direction,
  amount: _l(lempiras),
  occurredAt: at,
  source: source,
  status: status,
  merchant: name,
  accountId: account,
);

void main() {
  final now = DateTime(2026, 12, 22, 20);
  final month = MoneyMonth.calendar(now);

  List<MoneyNotice> notices({
    List<Transaction> txs = const [],
    List<Transaction> monthTxs = const [],
    List<RecurringPayment> recurring = const [],
    List<CategoryBudget> budgets = const [],
    List<DueItem> due = const [],
    Money? projected,
    Money? liquid,
    DateTime? at,
  }) => moneyNotices(
    now: at ?? now,
    currency: Currency.hnl,
    month: month,
    transactions: txs,
    monthTxs: monthTxs,
    recurring: recurring,
    budgets: budgets,
    due: due,
    projected: projected,
    liquid: liquid,
  );

  test('all well says nothing', () => expect(notices(), isEmpty));

  group('before the next income', () {
    DueItem due(int day, int amount, {bool income = false}) => DueItem(
      kind: DueKind.recurring,
      label: 'x',
      due: DateTime(2026, 12, day),
      amount: _l(amount),
      income: income,
    );

    test('tells what is missing, counting only what comes first', () {
      final n = notices(
        due: [
          due(24, 3000),
          due(28, 9000, income: true),
          due(29, 5000),
        ],
        liquid: _l(2000),
      ).single;
      expect(n, isA<ShortBeforePayday>());
      n as ShortBeforePayday;
      expect(n.missing, _l(1000));
      expect(n.due, _l(3000));
      expect(n.until, DateTime(2026, 12, 28));
    });

    test('is quiet with enough money or no known income', () {
      expect(
        notices(
          due: [due(24, 3000), due(28, 9000, income: true)],
          liquid: _l(3000),
        ),
        isEmpty,
      );
      expect(notices(due: [due(24, 3000)], liquid: _l(1)), isEmpty);
    });
  });

  group('written down twice', () {
    final day = DateTime(2026, 12, 21, 12);

    test('by hand and by the bank: the one by hand is the extra', () {
      final hand = _tx(day, 450, name: null, source: TransactionSource.manual);
      final bank = _tx(day.add(const Duration(hours: 2)), 450);
      for (final txs in [
        [hand, bank],
        [bank, hand],
      ]) {
        final n = notices(txs: txs).single as PossibleDuplicate;
        expect(n.extra, hand);
        expect(n.kept, bank);
      }
    });

    test('the one of a fixed payment stays', () {
      final fixed = _tx(day, 350, name: 'Netflix').copyAs(
        TransactionSource.scheduled,
      );
      final bank = _tx(day, 350, name: 'NETFLIX.COM');
      final n = notices(txs: [fixed, bank]).single as PossibleDuplicate;
      expect(n.kept, fixed);
    });

    test('two charges of the same source are two charges', () {
      expect(notices(txs: [_tx(day, 450), _tx(day, 450)]), isEmpty);
    });

    test('another place, account or day is another movement', () {
      const hand = TransactionSource.manual;
      for (final other in [
        _tx(day, 450, name: 'Farmacia', source: hand),
        _tx(day, 450, account: 'cash', source: hand),
        _tx(day.subtract(const Duration(days: 1)), 450, source: hand),
        _tx(day, 451, source: hand),
      ]) {
        expect(notices(txs: [_tx(day, 450), other]), isEmpty);
      }
    });
  });

  group('the pace of the month', () {
    final income = _tx(
      DateTime(2026, 12),
      20000,
      direction: TransactionDirection.income,
    );

    test('warns when it ends over the income', () {
      final n =
          notices(monthTxs: [income], projected: _l(23000)).single
              as OverIncomePace;
      expect(n.over, _l(3000));
    });

    test('a little over, or no income, is not told', () {
      expect(notices(monthTxs: [income], projected: _l(20500)), isEmpty);
      expect(notices(projected: _l(20500)), isEmpty);
    });
  });

  group('budgets', () {
    CategoryBudget budget(int spent) => CategoryBudget(
      category: const Category(
        id: 'food',
        name: 'Comida',
        icon: 'restaurant',
        isDefault: true,
      ),
      spent: spent * 100,
      limit: 100000,
      hasOwnLimit: true,
    );
    final tenth = DateTime(2026, 12, 10);

    test('one that runs out early is told', () {
      final n =
          notices(budgets: [budget(850)], at: tenth).single as BudgetRunningOut;
      expect(n.usedPct, 85);
      expect(n.left, _l(150));
      expect(n.daysLeft, 21);
    });

    test('not when the month is as far gone, nor once it is over', () {
      expect(notices(budgets: [budget(850)]), isEmpty);
      expect(notices(budgets: [budget(700)], at: tenth), isEmpty);
      expect(notices(budgets: [budget(1200)], at: tenth), isEmpty);
    });
  });

  group('unusual spending', () {
    List<Transaction> usual(int amount) => [
      for (var d = 1; d <= 5; d++) _tx(DateTime(2026, 12, d * 2), amount),
    ];

    test('three times the usual at the same place is told', () {
      final odd = _tx(DateTime(2026, 12, 20), 1200);
      final n = notices(txs: [...usual(300), odd]).single as UnusualSpend;
      expect(n.movement, odd);
      expect(n.usual, _l(300));
    });

    test('small, old or first purchases are not', () {
      expect(
        notices(txs: [...usual(50), _tx(DateTime(2026, 12, 20), 300)]),
        isEmpty,
      );
      expect(
        notices(txs: [...usual(300), _tx(DateTime(2026, 12, 12), 1200)]),
        isEmpty,
      );
      expect(notices(txs: [_tx(DateTime(2026, 12, 20), 9000)]), isEmpty);
    });
  });

  group('subscriptions', () {
    List<Transaction> monthly({int extra = 0}) => [
      for (var m = 9; m <= 12; m++)
        _tx(DateTime(2026, m, 11 + m % 2), 119 + extra * m, name: 'SPOTIFY'),
    ];
    RecurringPayment fixed(String name) => RecurringPayment(
      id: 'r',
      name: name,
      direction: TransactionDirection.expense,
      amount: _l(119),
      dayOfMonth: 12,
      active: false,
    );

    test('a monthly charge out of the fixed payments is told', () {
      final n = notices(txs: monthly()).single as UnlistedSubscription;
      expect(n.day, inInclusiveRange(11, 12));
      expect(n.last.occurredAt.month, 12);
    });

    test('not when it is listed, even paused', () {
      expect(
        notices(txs: monthly(), recurring: [fixed('Spotify Premium')]),
        isEmpty,
      );
    });

    test('not when the amount changes, stopped or comes more often', () {
      expect(notices(txs: monthly(extra: 60)), isEmpty);
      expect(notices(txs: monthly().take(3).toList(), at: now), isEmpty);
      expect(
        notices(
          txs: [
            ...monthly(),
            for (var m = 9; m <= 12; m++)
              _tx(DateTime(2026, m, 20), 119, name: 'SPOTIFY'),
          ],
        ),
        isEmpty,
      );
    });
  });

  test('what waits for review does not count', () {
    expect(
      notices(
        txs: [
          for (var m = 9; m <= 12; m++)
            _tx(
              DateTime(2026, m, 12),
              119,
              status: TransactionStatus.pendingReview,
            ),
        ],
      ),
      isEmpty,
    );
  });
}

extension on Transaction {
  Transaction copyAs(TransactionSource source) => Transaction(
    id: id,
    userId: userId,
    direction: direction,
    amount: amount,
    occurredAt: occurredAt,
    source: source,
    status: status,
    merchant: merchant,
    accountId: accountId,
  );
}
