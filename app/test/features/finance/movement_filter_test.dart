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
