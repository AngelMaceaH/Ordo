import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/presentation/accounts_page.dart';

Account _a(String id, String? inst) => Account(
  id: id,
  name: id,
  kind: AccountKind.debit,
  currency: Currency.hnl,
  institution: inst,
);

void main() {
  final accounts = [
    _a('cash', null),
    _a('elga', 'ELGA'),
    _a('fico', 'Ficohsa'),
    _a('bac', 'BAC'),
    _a('pais', 'Banpaís'),
  ];

  test('default order: known banks, then cash last', () {
    expect(groupByInstitution(accounts).map((g) => g.$1), [
      'BAC',
      'Banpaís',
      'ELGA',
      'Ficohsa',
      'Efectivo y otras',
    ]);
  });

  test('priority banks go first, in the given order', () {
    expect(
      groupByInstitution(accounts, first: ['Ficohsa', 'BAC']).map((g) => g.$1),
      ['Ficohsa', 'BAC', 'Banpaís', 'ELGA', 'Efectivo y otras'],
    );
  });
}
