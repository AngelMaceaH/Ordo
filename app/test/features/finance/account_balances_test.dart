import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/account_balances.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';

final DateTime _at = DateTime(2026, 12, 20, 19);
int _n = 0;

Transaction _tx(
  String? account,
  TransactionDirection d,
  int minor,
  DateTime when, {
  TransactionStatus status = TransactionStatus.confirmed,
  String? ref,
  String? to,
}) => Transaction(
  id: 't${_n++}',
  userId: 'u',
  direction: d,
  amount: Money(minor, Currency.hnl),
  occurredAt: when,
  source: TransactionSource.email,
  status: status,
  accountId: account,
  toAccountId: to,
  externalRef: ref,
);

Account _acc(String id, AccountKind kind, int? balance) => Account(
  id: id,
  name: id,
  kind: kind,
  currency: Currency.hnl,
  balance: balance == null ? null : Money(balance, Currency.hnl),
  balanceAt: balance == null ? null : _at,
);

void main() {
  const exp = TransactionDirection.expense;
  const inc = TransactionDirection.income;
  final later = _at.add(const Duration(hours: 1));
  final before = _at.subtract(const Duration(hours: 1));

  test('adds confirmed movements after the stated balance', () {
    final balances = computeBalances(
      [
        _acc('deb', AccountKind.debit, 1000000),
        _acc('cred', AccountKind.credit, -200000),
        _acc('none', AccountKind.cash, null),
      ],
      [
        _tx('deb', inc, 3400000, later),
        _tx('deb', exp, 100000, later),
        _tx('deb', exp, 999, before), // already in the stated balance
        _tx('deb', exp, 999, later, status: TransactionStatus.pendingReview),
        _tx('cred', exp, 50000, later),
        _tx('cred', inc, 200000, later), // card payment
        _tx('none', exp, 5000, before),
      ],
    );
    expect(balances['deb'], const Money(4300000, Currency.hnl));
    expect(balances['cred'], const Money(-50000, Currency.hnl));
    // No stated balance: starts at zero and counts every movement.
    expect(balances['none'], const Money(-5000, Currency.hnl));
  });

  test('loan goes down with confirmed installments, never above zero', () {
    final loans = [_acc('loan', AccountKind.loan, -500000)];
    final ref = '${loanInstallmentRefPrefix('loan')}2027-01';
    expect(
      computeBalances(loans, [
        _tx('deb', exp, 258637, later, ref: ref),
        _tx('deb', exp, 258637, later, ref: 'loan:other:2027-01'),
        _tx(
          'deb',
          exp,
          1,
          later,
          ref: ref,
          status: TransactionStatus.pendingReview,
        ),
      ])['loan'],
      const Money(-241363, Currency.hnl),
    );
    expect(
      computeBalances(loans, [
        _tx('deb', exp, 300000, later, ref: ref),
        _tx('deb', exp, 300000, later, ref: '${ref}x'),
      ])['loan'],
      const Money(0, Currency.hnl),
    );
  });

  test('net worth splits assets and debts', () {
    final w = netWorth({
      'a': const Money(500000, Currency.hnl),
      'b': const Money(-120000, Currency.hnl),
      'c': const Money(1000, Currency.usd),
    });
    expect(w[Currency.hnl]!.assets, const Money(500000, Currency.hnl));
    expect(w[Currency.hnl]!.debts, const Money(120000, Currency.hnl));
    expect(w[Currency.hnl]!.net, const Money(380000, Currency.hnl));
    expect(w[Currency.usd]!.net, const Money(1000, Currency.usd));
  });

  test(
    'a transfer moves money between accounts without changing the total',
    () {
      final later = _at.add(const Duration(hours: 1));
      final balances = computeBalances(
        [
          _acc('bac', AccountKind.debit, 100000),
          _acc('ahorro', AccountKind.savings, 50000),
        ],
        [
          _tx('bac', TransactionDirection.transfer, 30000, later, to: 'ahorro'),
          _tx(
            'bac',
            TransactionDirection.transfer,
            999,
            later,
            status: TransactionStatus.pendingReview,
          ),
        ],
      );
      expect(balances['bac']!.minorUnits, 70000);
      expect(balances['ahorro']!.minorUnits, 80000);
    },
  );

  test(
    'a transfer must go to another account, and only transfers have one',
    () {
      expect(
        () => _tx('a', TransactionDirection.transfer, 1, _at, to: 'a'),
        throwsArgumentError,
      );
      expect(
        () => _tx('a', TransactionDirection.expense, 1, _at, to: 'b'),
        throwsArgumentError,
      );
    },
  );
}
