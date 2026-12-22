import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/planning/domain/card_room.dart';

Money _l(int minor) => Money(minor, Currency.hnl);

Account _loan(String id, int installment, String from) => Account(
  id: id,
  name: id,
  kind: AccountKind.loan,
  currency: Currency.hnl,
  loanInstallment: _l(installment),
  payFromAccountId: from,
);

final List<Account> _accounts = [
  const Account(
    id: 'card',
    name: 'Tarjeta',
    kind: AccountKind.credit,
    currency: Currency.hnl,
  ),
  const Account(
    id: 'debit',
    name: 'Débito',
    kind: AccountKind.debit,
    currency: Currency.hnl,
  ),
  _loan('coop', 258637, 'debit'),
  _loan('store', 300200, 'card'),
];

CardRoom? _room({int income = 3400000, int budgeted = 2600000, int? coop}) =>
    cardRoom(
      income: income,
      budgeted: budgeted,
      accounts: _accounts,
      balances: {
        'card': _l(-2126000),
        'debit': _l(1888534),
        'coop': _l(coop ?? -510109),
        'store': _l(-1509700),
      },
      offCardByMonth: [171200, 0],
    );

Transaction _tx(
  int minor, {
  String account = 'debit',
  String? category,
  String? ref,
  LoanRole? loan,
  TransactionDirection direction = TransactionDirection.expense,
}) => Transaction(
  id: '$minor',
  userId: 'u',
  direction: direction,
  amount: _l(minor),
  occurredAt: DateTime(2026, 12, 5),
  source: TransactionSource.manual,
  status: TransactionStatus.confirmed,
  accountId: account,
  categoryId: category,
  externalRef: ref,
  loan: loan,
  counterparty: loan == null ? null : 'X',
);

void main() {
  test('the limit is what the salary leaves after saving and the rest', () {
    final room = _room()!;
    expect(room.saving, 800000);
    // The loan charged to the card is already part of its debt.
    expect(room.loans, 258637);
    expect(room.limit, 2170163);
    expect(room.left, 44163);
  });

  test('a loan never takes more than what is owed', () {
    expect(_room(coop: -10000)!.loans, 10000);
    expect(_room(coop: 0)!.loans, 0);
  });

  test('goes negative when the card takes from the savings', () {
    expect(_room(budgeted: 2000000)!.left, lessThan(0));
    final tight = _room(income: 100000)!;
    expect(tight.saving, 0);
    expect(tight.limit, 0);
  });

  test('nothing without income, budgets or a card', () {
    expect(_room(income: 0), isNull);
    expect(_room(budgeted: 0), isNull);
    expect(
      cardRoom(
        income: 1,
        budgeted: 1,
        accounts: const [],
        balances: const {},
        offCardByMonth: const [],
      ),
      isNull,
    );
  });

  test('counts only the usual spending off the card', () {
    final spent = offCardSpending(
      [
        _tx(100),
        _tx(1000, account: 'card'),
        _tx(2000, category: 'emergency'),
        _tx(3000, ref: 'loan:coop:2026-12'),
        _tx(4000, loan: LoanRole.lent),
        _tx(5000, direction: TransactionDirection.income),
      ],
      _accounts,
      except: {'emergency'},
    );
    expect(spent, 100);
  });

  test('the next payday', () {
    expect(nextPayday(1, DateTime(2026, 12, 22, 9)), DateTime(2027));
    expect(nextPayday(1, DateTime(2027)), DateTime(2027, 2));
    expect(nextPayday(31, DateTime(2027, 2, 3)), DateTime(2027, 2, 28));
  });
}
