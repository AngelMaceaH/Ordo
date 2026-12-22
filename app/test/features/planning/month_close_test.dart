import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/money_month.dart';
import 'package:ordo/features/planning/domain/month_close.dart';
import 'package:ordo/features/planning/domain/planning.dart';

var _n = 0;
Transaction _tx(
  int minor,
  DateTime at, {
  String? category,
  String? name,
  bool income = false,
}) => Transaction(
  id: 't${_n++}',
  userId: 'u',
  direction: income
      ? TransactionDirection.income
      : TransactionDirection.expense,
  amount: Money(minor, Currency.hnl),
  occurredAt: at,
  source: TransactionSource.manual,
  status: TransactionStatus.confirmed,
  categoryId: category,
  merchant: name,
);

Transaction _salary(DateTime at) =>
    _tx(3400000, at, income: true, name: 'Salario');

const _categories = [
  Category(id: 'food', name: 'Comida', icon: 'restaurant', isDefault: true),
  Category(id: 'fun', name: 'Ocio', icon: 'movie', isDefault: true),
];

final _december = MoneyMonth(
  month: DateTime(2026, 12),
  from: DateTime(2026, 11, 30),
  to: DateTime(2026, 12, 20),
  paid: true,
);

MonthClose _close(
  int spent, {
  int? before,
  Map<String, int> limits = const {},
  int income = 1000000,
}) => closeMonth(
  period: _december,
  movements: [
    if (income > 0) _tx(income, DateTime(2026, 11, 30), income: true),
    if (spent > 0) _tx(spent, DateTime(2026, 12, 5), category: 'food'),
  ],
  previous: before == null ? null : [_tx(before, DateTime(2026, 11, 5))],
  categories: _categories,
  limits: limits,
);

void main() {
  test('the rating follows what was saved', () {
    expect(_close(800000).stars, 5); // 20 %
    expect(_close(850000).stars, 4); // 15 %
    expect(_close(900000).stars, 3); // 10 %
    expect(_close(950000).stars, 2); // 5 %
    expect(_close(1000000).stars, 1); // nothing
    expect(_close(1200000).stars, 1); // more than it had
    expect(_close(500000, income: 0).stars, isNull);
  });

  test('budgets and the month before weigh in', () {
    final kept = _close(
      800000,
      before: 900000,
      limits: const {'food': 800000, 'fun': 1000},
    );
    expect(kept.score, 100);
    expect(kept.exceeded, isEmpty);

    final over = _close(
      800000,
      before: 700000,
      limits: const {'food': 700000, 'fun': 1000},
    );
    // 50 of saving, half of the budgets and none of the trend.
    expect(over.score, 65);
    expect(over.stars, 4);
    expect(over.exceeded.single.category.name, 'Comida');
  });

  test('the share saved rounds down, below zero too', () {
    expect(_close(800001).savedPct, 19);
    expect(_close(1000001).savedPct, -1);
  });

  group('history', () {
    final movements = [
      _tx(900000, DateTime(2026, 11, 3), category: 'food'),
      _salary(DateTime(2026, 11, 30, 12)),
      _tx(2000000, DateTime(2026, 12, 4), category: 'food'),
      _salary(DateTime(2026, 12, 20, 9)),
      _tx(100000, DateTime(2026, 12, 21), category: 'fun'),
    ];
    List<MonthClose> closes(List<CloseRecord> records) => monthCloses(
      calendar: MoneyMonths.of(movements, DateTime(2026, 12, 22)),
      transactions: movements,
      categories: _categories,
      limits: const {'fun': 50000},
      records: records,
    );

    test('one close per month, the running one first', () {
      final [january, december, november] = closes(const []);
      expect(january.running, isTrue);
      expect(january.income.minorUnits, 3400000);
      expect(january.exceeded.single.category.id, 'fun');
      expect(december.running, isFalse);
      expect(december.income.minorUnits, 3400000);
      expect(december.expense.minorUnits, 2000000);
      // November was not recorded from its first day.
      expect(december.previousExpense, isNull);
      expect(november.stars, isNull);
    });

    test('a closed month keeps the budgets it closed with', () {
      expect(closes(const [])[1].budgeted, isEmpty);
      final record = CloseRecord(
        month: DateTime(2026, 12),
        closedOn: DateTime(2026, 12, 20),
        limits: const {'food': 1500000},
      );
      final saved = CloseRecord.fromJson(
        record.toJson().map(MapEntry.new),
      );
      expect(closes([saved])[1].exceeded.single.limit, 1500000);
      // Of another payday: the salary was moved.
      final moved = CloseRecord(
        month: DateTime(2026, 12),
        closedOn: DateTime(2026, 12, 18),
        limits: const {'food': 1500000},
      );
      expect(closes([moved])[1].budgeted, isEmpty);
    });
  });
}
