import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/account_draft.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/presentation/accounts_page.dart';

AccountDraft draft({
  AccountKind kind = AccountKind.debit,
  Money? installment,
  int? day,
  String name = 'Débito',
}) => AccountDraft(
  name: name,
  kind: kind,
  currency: Currency.hnl,
  institution: 'ELGA',
  matchLast4: const ['1234'],
  loanInstallment: installment,
  paymentDay: day,
  payFromAccountId: 'a1',
);

void main() {
  test('parseLast4 accepts separated groups and rejects junk', () {
    expect(AccountDraft.parseLast4(''), isEmpty);
    expect(AccountDraft.parseLast4('1234, 5678 1234'), ['1234', '5678']);
    expect(AccountDraft.parseLast4('123'), isNull);
    expect(AccountDraft.parseLast4('12a4'), isNull);
  });

  test('loans need installment and payment day in the account currency', () {
    expect(draft(kind: AccountKind.loan).validate(), isNotNull);
    expect(
      draft(
        kind: AccountKind.loan,
        installment: const Money(250000, Currency.usd),
        day: 20,
      ).validate(),
      isNotNull,
    );
    expect(
      draft(
        kind: AccountKind.loan,
        installment: const Money(250000, Currency.hnl),
        day: 32,
      ).validate(),
      isNotNull,
    );
    final ok = draft(
      kind: AccountKind.loan,
      installment: const Money(250000, Currency.hnl),
      day: 20,
    );
    expect(ok.validate(), isNull);
    expect(ok.toRow(), {
      'name': 'Débito',
      'kind': 'loan',
      'currency': 'HNL',
      'institution': 'ELGA',
      'match_last4': ['1234'],
      'loan_installment_minor': 250000,
      'payment_day': 20,
      'statement_day': null,
      'pay_from_account_id': 'a1',
      'balance_minor': null,
    });
  });

  test('non-loan accounts never send loan fields', () {
    final row = draft(
      installment: const Money(100, Currency.hnl),
      day: 5,
    ).toRow();
    expect(row['loan_installment_minor'], isNull);
    expect(row['payment_day'], isNull);
    expect(row['pay_from_account_id'], isNull);
    expect(draft(name: '  ').validate(), isNotNull);
  });

  test('groupByInstitution orders known banks first and cash last', () {
    Account a(String id, String? inst) => Account(
      id: id,
      name: id,
      kind: AccountKind.debit,
      currency: Currency.hnl,
      institution: inst,
    );
    final groups = groupByInstitution([
      a('cash', null),
      a('f1', 'Ficohsa'),
      a('x', 'Zeta Coop'),
      a('b1', 'BAC'),
      a('f2', 'Ficohsa'),
    ]);
    expect(groups.map((g) => g.$1), [
      'BAC',
      'Ficohsa',
      'Zeta Coop',
      'Efectivo y otras',
    ]);
    expect(groups[1].$2.map((x) => x.id), ['f1', 'f2']);
  });

  test('balance must be in the account currency and is sent signed', () {
    const debt = AccountDraft(
      name: 'Crédito',
      kind: AccountKind.credit,
      currency: Currency.hnl,
      balance: Money(-120000, Currency.hnl),
    );
    expect(debt.validate(), isNull);
    expect(debt.toRow()['balance_minor'], -120000);
    expect(
      const AccountDraft(
        name: 'X',
        kind: AccountKind.debit,
        currency: Currency.hnl,
        balance: Money(1, Currency.usd),
      ).validate(),
      isNotNull,
    );
  });
}
