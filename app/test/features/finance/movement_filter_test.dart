import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/movement_filter.dart';

const TransactionDirection _exp = TransactionDirection.expense;
const TransactionDirection _inc = TransactionDirection.income;

Transaction _tx(
  String id,
  int minor,
  int day, {
  TransactionDirection d = _exp,
  String? merchant,
  String? note,
  String? account,
  String? category,
  LoanRole? loan,
}) => Transaction(
  id: id,
  userId: 'u',
  direction: d,
  amount: Money(minor, Currency.hnl),
  occurredAt: DateTime(2026, 12, day),
  source: TransactionSource.manual,
  status: TransactionStatus.confirmed,
  merchant: merchant,
  note: note,
  accountId: account,
  categoryId: category,
  loan: loan,
  counterparty: loan == null ? null : 'Ana',
);

void main() {
  final txs = [
    _tx('a', 296000, 3, merchant: 'Envío ACH a tercero', account: 'bp'),
    _tx('b', 15000, 1, merchant: 'Oscar Armando Orellana', account: 'bac'),
    _tx(
      'c',
      500000,
      6,
      d: _inc,
      merchant: 'Michael Andrés Rivera',
      account: 'fic',
    ),
    _tx('d', 15000, 5, merchant: 'Mi Claro', note: 'Recarga', account: 'bac'),
  ];
  const names = {'bp': 'Débito 7173', 'bac': 'Débito Lempiras 5030'};

  List<String> ids(MovementFilter f) => [
    for (final t in applyMovementFilter(txs, f, accountNames: names)) t.id,
  ];

  test('a category brings its parts, and none is one too', () {
    final spent = [
      _tx('whole', 100, 5, category: 'food'),
      _tx('part', 100, 4, category: 'home'),
      _tx('car', 100, 3, category: 'car'),
      _tx('none', 100, 2),
      _tx('gone', 100, 1, category: 'deleted'),
      _tx('salary', 100, 1, d: _inc),
    ];
    const wholes = {'food': 'food', 'home': 'food', 'car': 'car'};
    List<String> of(String id) => [
      for (final t in applyMovementFilter(
        spent,
        MovementFilter(categoryId: id),
        wholes: wholes,
      ))
        t.id,
    ];
    expect(of('food'), ['whole', 'part']);
    expect(of('home'), ['part']);
    expect(of(MovementFilter.noCategory), ['none', 'gone']);
    expect(const MovementFilter(categoryId: 'car').isDefault, isFalse);
  });

  test('newest first by default', () {
    expect(ids(const MovementFilter()), ['c', 'd', 'a', 'b']);
  });

  test('sorts by amount, ties newest first', () {
    expect(ids(const MovementFilter(sort: MovementSort.largest)), [
      'c',
      'a',
      'd',
      'b',
    ]);
    expect(ids(const MovementFilter(sort: MovementSort.smallest)), [
      'd',
      'b',
      'a',
      'c',
    ]);
    expect(ids(const MovementFilter(sort: MovementSort.oldest)), [
      'b',
      'a',
      'd',
      'c',
    ]);
  });

  test('filters by direction and account', () {
    expect(ids(const MovementFilter(direction: _inc)), ['c']);
    expect(ids(const MovementFilter(accountId: 'bac')), ['d', 'b']);
  });

  test('money lent is not an expense, but stays among all', () {
    final lent = [
      _tx('spent', 100, 2),
      _tx('lent', 100, 1, loan: LoanRole.lent),
    ];
    List<String> of(MovementFilter f) => [
      for (final t in applyMovementFilter(lent, f)) t.id,
    ];
    expect(of(const MovementFilter(direction: _exp)), ['spent']);
    expect(of(const MovementFilter()), ['spent', 'lent']);
    expect(of(const MovementFilter(query: '1.00')), ['spent', 'lent']);
  });

  test('searches merchant, note, account and amount, ignoring accents', () {
    expect(ids(const MovementFilter(query: 'andres')), ['c']);
    expect(ids(const MovementFilter(query: 'envio ach')), ['a']);
    expect(ids(const MovementFilter(query: 'recarga')), ['d']);
    expect(ids(const MovementFilter(query: '7173')), ['a']);
    expect(ids(const MovementFilter(query: '2,960')), ['a']);
    expect(ids(const MovementFilter(query: '2960.00')), ['a']);
    expect(ids(const MovementFilter(query: 'nada')), isEmpty);
  });

  test('copyWith can clear the direction', () {
    const f = MovementFilter(direction: _inc);
    expect(f.copyWith(direction: () => null).direction, isNull);
    expect(f.copyWith(query: 'x').direction, _inc);
    expect(const MovementFilter().isDefault, isTrue);
    expect(f.isDefault, isFalse);
  });
}
