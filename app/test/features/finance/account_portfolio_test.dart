import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/account_portfolio.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';

Account _acc(
  String id,
  AccountKind kind, {
  String? bank,
  Currency currency = Currency.hnl,
}) => Account(
  id: id,
  name: id,
  kind: kind,
  currency: currency,
  institution: bank,
);

int _n = 0;
Transaction _tx(
  int minor,
  DateTime when, {
  TransactionDirection d = TransactionDirection.expense,
  TransactionStatus status = TransactionStatus.confirmed,
  Currency currency = Currency.hnl,
}) => Transaction(
  id: 't${_n++}',
  userId: 'u',
  direction: d,
  amount: Money(minor, currency),
  occurredAt: when,
  source: TransactionSource.manual,
  status: status,
);

void main() {
  group('portfolio', () {
    final accounts = [
      _acc('deb', AccountKind.debit, bank: 'BAC'),
      _acc('card', AccountKind.credit, bank: 'BAC'),
      _acc('sav', AccountKind.savings, bank: 'Banpaís'),
      _acc('apo', AccountKind.contribution, bank: 'ELGA'),
      _acc('loan', AccountKind.loan, bank: 'ELGA'),
      _acc('cash', AccountKind.cash),
      _acc('usd', AccountKind.debit, bank: 'BAC', currency: Currency.usd),
    ];
    final balances = {
      'deb': const Money(1888534, Currency.hnl),
      'card': const Money(-1792673, Currency.hnl),
      'sav': const Money(4707328, Currency.hnl),
      'apo': const Money(2761948, Currency.hnl),
      'loan': const Money(-768413, Currency.hnl),
      'cash': const Money(2200, Currency.hnl),
      'usd': const Money(87, Currency.usd),
    };

    test('splits balances by holding, ignoring other currencies', () {
      final p = portfolio(accounts, balances, Currency.hnl);
      expect(p.of(Holding.available), 1888534 + 2200);
      expect(p.of(Holding.savings), 4707328);
      expect(p.of(Holding.contributions), 2761948);
      expect(p.of(Holding.cards), 1792673);
      expect(p.of(Holding.loans), 768413);
      // Contributions are locked.
      expect(p.assets, 1888534 + 2200 + 4707328);
      expect(p.debts, 1792673 + 768413);
      expect(p.liquid, 1888534 + 2200 + 4707328);
      expect(p.debtRatio, closeTo(2561086 / 6598062, 1e-9));
    });

    test('lends against the contributions, never rounding up', () {
      expect(
        loanAgainst(const Money(2761948, Currency.hnl)),
        const Money(2623850, Currency.hnl),
      );
    });

    test('ranks institutions by what they hold, largest first', () {
      final p = portfolio(accounts, balances, Currency.hnl);
      expect(p.assetsByInstitution, [
        ('Banpaís', 4707328),
        ('BAC', 1888534),
        ('', 2200),
      ]);
    });

    test('a card paid in excess counts as an asset of no holding', () {
      final p = portfolio(
        [_acc('card', AccountKind.credit, bank: 'BAC')],
        {'card': const Money(5000, Currency.hnl)},
        Currency.hnl,
      );
      expect(p.debts, 0);
      expect(p.assets, 0);
      expect(p.debtRatio, isNull);
    });
  });

  group('monthlySpend', () {
    final now = DateTime(2026, 12, 20);

    test('never spreads a young history over less than 30 days', () {
      final m = monthlySpend(
        [
          _tx(300000, DateTime(2026, 12, 2)),
          _tx(100000, DateTime(2026, 12, 10)),
          _tx(999, DateTime(2026, 12, 10), d: TransactionDirection.income),
          _tx(
            999,
            DateTime(2026, 12, 10),
            status: TransactionStatus.pendingReview,
          ),
          _tx(999, DateTime(2026, 12, 10), currency: Currency.usd),
        ],
        Currency.hnl,
        now,
      );
      expect(m, const Money(400000, Currency.hnl));
    });

    test('averages per 30 days over a longer history', () {
      final m = monthlySpend(
        [_tx(600000, DateTime(2026, 10, 22))], // 60 days, both ends counted
        Currency.hnl,
        now,
      );
      expect(m, const Money(300000, Currency.hnl));
    });

    test('is null without expenses', () {
      expect(monthlySpend(const [], Currency.hnl, now), isNull);
    });
  });
}
