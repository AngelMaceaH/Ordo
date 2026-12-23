import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/planning/domain/payday_plan.dart';
import 'package:ordo/features/planning/domain/planning.dart';

Money _l(int minor) => Money(minor, Currency.hnl);

const _payroll = Account(
  id: 'pay',
  name: 'Cuenta de ahorro',
  kind: AccountKind.savings,
  currency: Currency.hnl,
);
const _savings = Account(
  id: 'sav',
  name: 'Ahorros',
  kind: AccountKind.savings,
  currency: Currency.hnl,
);
const _card = Account(
  id: 'card',
  name: 'Visa',
  kind: AccountKind.credit,
  currency: Currency.hnl,
);
final _loan = Account(
  id: 'loan',
  name: 'Préstamo',
  kind: AccountKind.loan,
  currency: Currency.hnl,
  paymentDay: 15,
  loanInstallment: _l(200000),
  payFromAccountId: 'pay',
);

final _payday = DateTime(2027);
final _salaryAt = DateTime(2027, 1, 1, 9);

Transaction _tx(
  int minor,
  DateTime at, {
  TransactionDirection direction = TransactionDirection.expense,
  String? from,
  String? to,
  String? ref,
}) => Transaction(
  id: '$minor$at$from$to',
  userId: 'u',
  direction: direction,
  amount: _l(minor),
  occurredAt: at,
  source: TransactionSource.manual,
  status: TransactionStatus.confirmed,
  accountId: from,
  toAccountId: to,
  externalRef: ref,
);

Transaction _move(int minor, DateTime at, String from, String to) => _tx(
  minor,
  at,
  direction: TransactionDirection.transfer,
  from: from,
  to: to,
);

RecurringPayment _fixed(String name, int minor, int day, {String? account}) =>
    RecurringPayment(
      id: name,
      name: name,
      direction: TransactionDirection.expense,
      amount: _l(minor),
      dayOfMonth: day,
      active: true,
      accountId: account,
    );

PaydayPlan _plan({
  int card = -1000000,
  int loan = -5000000,
  DateTime? salaryAt,
  bool expected = false,
  List<Transaction> movements = const [],
  List<RecurringPayment> recurring = const [],
  int salary = 3400000,
}) => paydayPlan(
  payday: _payday,
  next: DateTime(2027, 2),
  salaryAt: expected ? null : salaryAt ?? _salaryAt,
  salary: salary,
  accounts: [_payroll, _savings, _card, _loan],
  balances: {'card': _l(card), 'loan': _l(loan)},
  transactions: movements,
  recurring: recurring,
  offCard: 300000,
  salaryAccount: 'pay',
  savings: _savings,
);

void main() {
  test('what is left after the card, the bills and the cash is to save', () {
    final plan = _plan(
      recurring: [
        _fixed('Internet', 100000, 10, account: 'pay'),
        // The card already owes it.
        _fixed('Netflix', 35000, 12, account: 'card'),
      ],
    );
    expect(plan.cardsOwed, 1000000);
    expect(plan.bills.map((b) => b.name), ['Internet', 'Préstamo']);
    expect(plan.billsTotal, 300000);
    expect(plan.toSave, 3400000 - 1000000 - 300000 - 300000);
    expect(plan.stepsLeft, 2);
  });

  test('new purchases with the card are not of this salary', () {
    final plan = _plan(
      card: -1050000,
      movements: [
        _tx(200000, _salaryAt.subtract(const Duration(days: 2)), from: 'card'),
        _tx(50000, _salaryAt.add(const Duration(days: 1)), from: 'card'),
      ],
    );
    expect(plan.cardsOwed, 1000000);
  });

  test('paying the card finishes its step and keeps the rest the same', () {
    final before = _plan();
    // Paid that morning, before writing the salary down.
    final plan = _plan(
      card: 0,
      movements: [_move(1000000, DateTime(2027, 1, 1, 7), 'pay', 'card')],
    );
    expect(plan.cardsOwed, 1000000);
    expect(plan.cardsDone, isTrue);
    expect(plan.toSave, before.toSave);

    final half = _plan(
      card: -600000,
      movements: [_move(400000, DateTime(2027, 1, 2), 'pay', 'card')],
    );
    expect(half.cardsLeft, 600000);
    expect(half.cardsDone, isFalse);
  });

  test('a paid installment stays in the plan as paid', () {
    final plan = _plan(
      loan: -4800000,
      movements: [
        _tx(
          200000,
          DateTime(2027, 1, 15),
          from: 'pay',
          ref: 'loan:loan:2027-01',
        ),
      ],
    );
    expect(plan.bills.single.paid, isTrue);
    expect(plan.billsTotal, 200000);
  });

  test('a loan never asks for more than what is owed', () {
    expect(_plan(loan: -50000).bills.single.amount, 50000);
    expect(_plan(loan: 0).bills, isEmpty);
  });

  test('moving money to the savings finishes the last step', () {
    final to = _plan().toSave;
    final day = DateTime(2027, 1, 2);
    // A rounder amount is fine.
    expect(
      _plan(movements: [_move(to * 95 ~/ 100, day, 'pay', 'sav')]).savingDone,
      isTrue,
    );
    final some = _plan(movements: [_move(to ~/ 2, day, 'pay', 'sav')]);
    expect(some.savingDone, isFalse);
    expect(some.saveLeft, to - to ~/ 2);
    // Back to the account of the salary is not saving.
    expect(_plan(movements: [_move(to, day, 'sav', 'pay')]).saved, 0);
  });

  test('a salary that does not reach says how much is missing', () {
    final plan = _plan(salary: 1200000);
    expect(plan.toSave, isNegative);
    expect(plan.saveLeft, 0);
    expect(plan.stepsLeft, 1);
  });

  test('before the salary it counts what is owed today', () {
    final plan = _plan(expected: true);
    expect(plan.expected, isTrue);
    expect(plan.cardsOwed, 1000000);
    expect(plan.saved, 0);
  });
}
