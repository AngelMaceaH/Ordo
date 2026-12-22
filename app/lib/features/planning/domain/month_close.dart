import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/money_month.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/planning/domain/category_budget.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';

/// For how many days after payday the close still opens by itself.
const int closeNoticeDays = 15;

/// The budgets a month closed with, so changing them later doesn't change
/// its rating.
@immutable
final class CloseRecord {
  const CloseRecord({
    required this.month,
    required this.closedOn,
    required this.limits,
  });

  factory CloseRecord.fromJson(Map<String, dynamic> json) => CloseRecord(
    month: DateTime.parse(json['month'] as String),
    closedOn: DateTime.parse(json['closed_on'] as String),
    limits: {
      for (final e in (json['limits'] as Map<String, dynamic>).entries)
        e.key: (e.value as num).toInt(),
    },
  );

  /// Day 1 of the month it is named after.
  final DateTime month;

  /// Day the next salary came.
  final DateTime closedOn;

  /// HNL minor units by category id.
  final Map<String, int> limits;

  /// A salary moved to another day closes the month again.
  bool isOf(MoneyMonth m) => month == m.month && closedOn == m.to;

  Map<String, Object?> toJson() => {
    'month': month.toIso8601String(),
    'closed_on': closedOn.toIso8601String(),
    'limits': limits,
  };
}

/// What the rating looks at.
enum CloseCriterion {
  /// Share of the income kept.
  saving(50),

  /// Categories that stayed within their budget.
  budgets(30),

  /// Spending against the month before.
  trend(20);

  const CloseCriterion(this.points);

  /// The most it gives.
  final int points;
}

/// How a month went, in HNL.
@immutable
final class MonthClose {
  const MonthClose({
    required this.period,
    required this.running,
    required this.income,
    required this.expense,
    required this.previousExpense,
    required this.categories,
    required this.uncategorized,
    required this.biggest,
    required this.repaid,
    required this.scores,
  });

  final MoneyMonth period;

  /// Not closed yet: its figures and rating are provisional.
  final bool running;
  final Money income;
  final Money expense;

  /// Null unless the whole month before was recorded.
  final Money? previousExpense;

  /// Main categories with spending or a budget, the most spent first.
  final List<CategoryBudget> categories;

  /// Spending without a category, in minor units.
  final int uncategorized;
  final Transaction? biggest;

  /// Minor units paid back by each person.
  final Map<String, int> repaid;

  /// Points per criterion; without those that can't be told.
  final Map<CloseCriterion, int> scores;

  Money get saved => income - expense;

  /// Whole percent of the income kept, rounded down; null without income.
  int? get savedPct {
    if (income.minorUnits <= 0) return null;
    final hundreds = saved.minorUnits * 100;
    return (hundreds - hundreds % income.minorUnits) ~/ income.minorUnits;
  }

  Iterable<CategoryBudget> get budgeted =>
      categories.where((c) => (c.limit ?? 0) > 0);

  /// Over their budget, the most exceeded first.
  List<CategoryBudget> get exceeded =>
      budgeted.where((c) => c.covered > c.limit!).toList()..sort(
        (a, b) => (b.covered - b.limit!).compareTo(a.covered - a.limit!),
      );

  /// 0 to 100; null without an income to judge.
  int? get score {
    if (!scores.containsKey(CloseCriterion.saving)) return null;
    final got = scores.values.fold(0, (a, b) => a + b);
    final most = scores.keys.fold(0, (sum, c) => sum + c.points);
    return got * 100 ~/ most;
  }

  /// 1 to 5; null without an income to judge.
  int? get stars => switch (score) {
    null => null,
    >= 85 => 5,
    >= 65 => 4,
    >= 45 => 3,
    >= 25 => 2,
    _ => 1,
  };
}

/// Points for keeping [pct] % of the income.
int _savingPoints(int pct) => switch (pct) {
  >= 20 => 50,
  >= 15 => 40,
  >= 10 => 30,
  >= 5 => 20,
  >= 0 => 10,
  _ => 0,
};

/// Sums up [period]. [movements] and [previous] are the ones that count in
/// it and in the month before; [limits] are the budgets it had, and
/// [previous] is null when that month was not recorded whole.
MonthClose closeMonth({
  required MoneyMonth period,
  required Iterable<Transaction> movements,
  required Iterable<Category> categories,
  required Map<String, int> limits,
  Iterable<Transaction>? previous,
  bool running = false,
}) {
  const hnl = Currency.hnl;
  final txs = [
    for (final t in movements)
      if (t.status == TransactionStatus.confirmed && t.amount.currency == hnl)
        t,
  ];
  final totals = summarize(txs)[hnl] ?? CurrencyTotals.zero(hnl);
  final before = previous == null
      ? null
      : (summarize(previous)[hnl] ?? CurrencyTotals.zero(hnl)).expense;

  final spend = spendByCategory(txs, hnl);
  final known = {for (final c in categories) c.id};
  final rows =
      categoryBudgets(
          categories: categories,
          limits: limits,
          spend: spend,
        ).where((c) => c.spent > 0 || (c.limit ?? 0) > 0).toList()
        ..sort((a, b) => b.spent.compareTo(a.spent));

  Transaction? biggest;
  final repaid = <String, int>{};
  for (final t in txs) {
    if (t.loan == LoanRole.repaid) {
      final who = t.counterparty ?? '';
      repaid[who] = (repaid[who] ?? 0) + t.amount.minorUnits;
    }
    if (isCountedSpend(t) &&
        (biggest == null || t.amount.compareTo(biggest.amount) > 0)) {
      biggest = t;
    }
  }

  MonthClose build(Map<CloseCriterion, int> scores) => MonthClose(
    period: period,
    running: running,
    income: totals.income,
    expense: totals.expense,
    previousExpense: before,
    categories: rows,
    uncategorized: spend.entries
        .where((e) => !known.contains(e.key))
        .fold(0, (sum, e) => sum + e.value),
    biggest: biggest,
    repaid: repaid,
    scores: scores,
  );

  final figures = build(const {});
  final budgets = figures.budgeted.length;
  final spent = totals.expense.minorUnits;
  final was = before?.minorUnits ?? 0;
  return build({
    if (figures.savedPct case final pct?)
      CloseCriterion.saving: _savingPoints(pct),
    if (budgets > 0)
      CloseCriterion.budgets:
          CloseCriterion.budgets.points *
          (budgets - figures.exceeded.length) ~/
          budgets,
    // A running month always looks cheaper than a whole one.
    if (was > 0 && !running)
      CloseCriterion.trend: spent <= was
          ? CloseCriterion.trend.points
          : spent * 10 <= was * 11
          ? CloseCriterion.trend.points ~/ 2
          : 0,
  });
}

/// The close of every month of [calendar] with movements, newest first.
/// [limits] are today's budgets, for the running month; closed ones use the
/// budgets they were recorded with, if any.
List<MonthClose> monthCloses({
  required MoneyMonths calendar,
  required Iterable<Transaction> transactions,
  required Iterable<Category> categories,
  required Map<String, int> limits,
  required Iterable<CloseRecord> records,
}) {
  final confirmed = [
    for (final t in transactions)
      if (t.status == TransactionStatus.confirmed) t,
  ];
  DateTime? since;
  for (final t in confirmed) {
    // Old debts may be written down long after they were made.
    if (t.loan != null) continue;
    final d = dayOf(t.occurredAt);
    if (since == null || d.isBefore(since)) since = d;
  }
  if (since == null) return const [];

  final current = calendar.current;
  List<Transaction> of(MoneyMonth m) =>
      spreadInstallments(confirmed, m.month, period: m);
  final result = <MonthClose>[];
  var month = current;
  var movements = of(month);
  while (month.to.isAfter(since)) {
    final before = calendar.previous(month);
    final beforeMovements = of(before);
    final record = records.where((r) => r.isOf(month)).firstOrNull;
    if (movements.isNotEmpty) {
      result.add(
        closeMonth(
          period: month,
          running: month == current,
          movements: movements,
          previous: since.isAfter(before.from) ? null : beforeMovements,
          categories: categories,
          limits: month == current ? limits : record?.limits ?? const {},
        ),
      );
    }
    month = before;
    movements = beforeMovements;
  }
  return result;
}
