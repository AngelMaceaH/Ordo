import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/finance/domain/movement_filter.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/reports/domain/report_period.dart';

/// Days with data an average or a projection needs before it says anything.
const int minDaysToProject = 7;

/// A year needs more than a week to be projected.
const int minDaysToProjectYear = 30;

/// Every weekday at least three times.
const int minDaysForWeekdays = 21;

/// Whether an expense repeats by itself or was decided on the spot.
enum SpendNature { fixed, installment, variable }

/// How much of a stretch of time has data behind it.
enum Coverage {
  /// Before the first movement: nothing is known, which is not zero.
  none,

  /// The records start, or today falls, inside it.
  partial,
  full,

  /// Has not begun.
  future,
}

/// Income and spending of a day, week or month of the report.
@immutable
final class ReportBucket {
  const ReportBucket({
    required this.from,
    required this.to,
    required this.income,
    required this.expense,
    required this.coverage,
    DateTime? name,
  }) : name = name ?? from;

  final DateTime from;
  final DateTime to;

  /// Day 1 of the month it is named after, for the user's months.
  final DateTime name;
  final Money income;
  final Money expense;
  final Coverage coverage;

  Money get net => income - expense;
  int? get savingsRatePct => percentOf(net.minorUnits, income.minorUnits);
}

/// A slice of the spending or the income, largest first in its list.
@immutable
final class ReportSlice {
  const ReportSlice(
    this.label,
    this.total,
    this.count, {
    this.id = '',
    this.toDate,
    this.previous,
  });

  final String label;
  final Money total;
  final int count;

  /// Of the category it is; empty for the rest.
  final String id;

  /// What of [total] has already happened, to compare with [previous].
  final Money? toDate;

  /// The same slice in the comparison window; null without one.
  final Money? previous;

  Money get average => Money(divRound(total.minorUnits, count), total.currency);
  int? get changePct => previous == null || toDate == null
      ? null
      : percentOf(
          toDate!.minorUnits - previous!.minorUnits,
          previous!.minorUnits,
        );
}

/// Purchases between two amounts.
@immutable
final class SizeBand {
  const SizeBand(this.min, this.max, this.total, this.count);

  final Money min;

  /// Exclusive; null for the last band.
  final Money? max;
  final Money total;
  final int count;
}

/// What the period before had by the same day.
@immutable
final class ReportComparison {
  const ReportComparison({
    required this.period,
    required this.income,
    required this.expense,
    required this.days,
    required this.dailyExpense,
  });

  final ReportPeriod period;
  final Money income;
  final Money expense;

  /// How many of its days were compared.
  final int days;

  /// Of all its days, to draw its whole pace.
  final List<int> dailyExpense;
}

/// Money that moved without being income or spending.
@immutable
final class OtherFlows {
  const OtherFlows({
    required this.saved,
    required this.withdrawn,
    required this.cardPaid,
    required this.lent,
    required this.repaid,
  });

  /// Into and out of savings accounts and contributions.
  final Money saved;
  final Money withdrawn;
  final Money cardPaid;
  final Money lent;
  final Money repaid;

  bool get isEmpty =>
      saved.isZero &&
      withdrawn.isZero &&
      cardPaid.isZero &&
      lent.isZero &&
      repaid.isZero;
}

enum FindingKind {
  /// [Finding.amount] came in on [Finding.day], just before the period.
  incomeJustBefore,

  /// [Finding.weekday] costs [Finding.pct] % of an average day.
  weekday,

  /// [Finding.label] takes [Finding.pct] % of the spending.
  topCategory,

  /// [Finding.label] grew by [Finding.pct] %.
  categoryUp,

  /// [Finding.count] purchases at [Finding.label].
  frequentMerchant,

  /// [Finding.count] purchases under the first [SizeBand].
  smallPurchases,

  /// The [Finding.count] largest purchases are [Finding.pct] % of the total.
  fewLargePurchases,

  /// More was lent than spent.
  lentMoreThanSpent,

  /// [Finding.pct] % of the spending has no category.
  uncategorized,
}

/// Something worth noticing in the period's habits.
@immutable
final class Finding {
  const Finding(
    this.kind, {
    this.amount,
    this.label,
    this.pct,
    this.count,
    this.weekday,
    this.day,
  });

  final FindingKind kind;
  final Money? amount;
  final String? label;
  final int? pct;
  final int? count;

  /// 1 is Monday.
  final int? weekday;
  final DateTime? day;
}

/// One period in one currency. Amounts are integer minor units; transfers
/// and personal loans are neither income nor spending, and purchases in
/// installments count through their monthly shares.
@immutable
final class Report {
  const Report({
    required this.period,
    required this.today,
    required this.currency,
    required this.trackedSince,
    required this.income,
    required this.expense,
    required this.expenseToDate,
    required this.incomeToDate,
    required this.coveredDays,
    required this.comparison,
    required this.buckets,
    required this.months,
    required this.dailyExpense,
    required this.byNature,
    required this.categories,
    required this.merchants,
    required this.accounts,
    required this.incomeSources,
    required this.weekdays,
    required this.sizes,
    required this.largest,
    required this.noSpendDays,
    required this.longestNoSpend,
    required this.projectedExpense,
    required this.monthlyAverage,
    required this.other,
    required this.otherCurrencyCount,
    required this.findings,
  });

  final ReportPeriod period;
  final DateTime today;
  final Currency currency;

  /// Day of the first movement ever; null without any.
  final DateTime? trackedSince;
  final Money income;
  final Money expense;

  /// Up to today: leaves out installments that fall later in the period.
  final Money expenseToDate;
  final Money incomeToDate;

  /// Days of the period with records, up to today.
  final int coveredDays;

  /// Null unless the whole previous period was recorded.
  final ReportComparison? comparison;

  /// Days for a week or a month, weeks for a quarter, months for a year.
  final List<ReportBucket> buckets;

  /// Whole months, for a quarter or a year.
  final List<ReportBucket> months;

  /// Minor units per day of the period.
  final List<int> dailyExpense;
  final Map<SpendNature, Money> byNature;
  final List<ReportSlice> categories;
  final List<ReportSlice> merchants;
  final List<ReportSlice> accounts;
  final List<ReportSlice> incomeSources;

  /// Average variable spending per weekday (0 is Monday); null with too few
  /// days to tell.
  final List<Money>? weekdays;
  final List<SizeBand> sizes;
  final List<Transaction> largest;
  final int noSpendDays;
  final int longestNoSpend;

  /// Spending at the end of a running period; null when closed or too soon.
  final Money? projectedExpense;

  /// Over the closed months with records from their first day.
  final Money? monthlyAverage;
  final OtherFlows other;

  /// Movements in another currency, which are not added up.
  final int otherCurrencyCount;
  final List<Finding> findings;

  Money get net => income - expense;
  int? get savingsRatePct => percentOf(net.minorUnits, income.minorUnits);
  bool get isEmpty => income.isZero && expense.isZero && other.isEmpty;
  bool get isRunning => period.contains(today);

  /// The records start after the period does.
  bool get startsLate => trackedSince?.isAfter(period.from) ?? false;

  Money get dailyAverage => Money(
    coveredDays == 0 ? 0 : divRound(expenseToDate.minorUnits, coveredDays),
    currency,
  );

  int? get expenseChangePct => comparison == null
      ? null
      : percentOf(
          expenseToDate.minorUnits - comparison!.expense.minorUnits,
          comparison!.expense.minorUnits,
        );

  int? get incomeChangePct => comparison == null
      ? null
      : percentOf(
          incomeToDate.minorUnits - comparison!.income.minorUnits,
          comparison!.income.minorUnits,
        );

  int? natureSharePct(SpendNature n) =>
      percentOf(byNature[n]!.minorUnits, expense.minorUnits);
}

/// Integer division rounded half away from zero; [b] must not be zero.
int divRound(int a, int b) {
  final q = (a.abs() * 2 + b.abs()) ~/ (b.abs() * 2);
  return (a < 0) != (b < 0) ? -q : q;
}

/// [part] as a whole percent of [total]; null when [total] is not positive.
int? percentOf(int part, int total) =>
    total <= 0 ? null : divRound(part * 100, total);

/// Upper limits of the purchase sizes, in minor units.
List<int> sizeLimits(Currency c) => switch (c) {
  Currency.hnl => const [20000, 50000, 100000, 300000],
  Currency.usd => const [1000, 2500, 5000, 15000],
};

/// A movement that counts, with what the report needs to know about it.
final class _Entry {
  const _Entry(this.tx, this.day, this.name, this.nature, this.original);

  /// The movement, or the monthly share of one.
  final Transaction tx;
  final DateTime day;
  final String? name;
  final SpendNature nature;
  final Transaction original;

  int get minor => tx.amount.minorUnits;
  bool get isIncome => tx.direction == TransactionDirection.income;
}

/// Builds the report of [period] from every movement the user has:
/// [transactions] must reach back past it, for installments and to know
/// since when there are records.
Report buildReport({
  required ReportPeriod period,
  required DateTime now,
  required Currency currency,
  required Iterable<Transaction> transactions,
  Iterable<Account> accounts = const [],
  Iterable<Category> categories = const [],
  Iterable<RecurringPayment> recurring = const [],
}) {
  final today = dayOf(now);
  final tomorrow = DateTime(today.year, today.month, today.day + 1);
  final confirmed = [
    for (final t in transactions)
      if (t.status == TransactionStatus.confirmed) t,
  ];
  final byId = {for (final t in confirmed) t.id: t};
  final recurringNames = {
    for (final r in recurring)
      if (!r.isIncome) foldForSearch(r.name.trim()),
  };

  // Loans may be written down long after they were made, so they don't tell
  // since when the user keeps records.
  DateTime? since;
  for (final t in confirmed) {
    if (t.loan != null) continue;
    final d = dayOf(t.occurredAt);
    if (since == null || d.isBefore(since)) since = d;
  }

  SpendNature natureOf(Transaction original) {
    if (original.installments != null) return SpendNature.installment;
    final ref = original.externalRef ?? '';
    return ref.startsWith('recurring:') ||
            ref.startsWith('loan:') ||
            recurringNames.contains(
              foldForSearch(original.merchant?.trim() ?? ''),
            )
        ? SpendNature.fixed
        : SpendNature.variable;
  }

  List<_Entry> entriesOf(ReportPeriod p) => [
    for (final m in p.months)
      for (final t in spreadInstallments(confirmed, m.month, period: m))
        if (t.countsInTotals &&
            t.amount.currency == currency &&
            p.contains(dayOf(t.occurredAt)))
          () {
            final original = byId[t.id] ?? byId[t.id.split('#').first]!;
            final name = original.merchant?.trim() ?? '';
            return _Entry(
              t,
              dayOf(t.occurredAt),
              name.isEmpty ? null : name,
              natureOf(original),
              original,
            );
          }(),
  ];

  int sum(Iterable<_Entry> es) => es.fold(0, (s, e) => s + e.minor);
  Money money(int minor) => Money(minor, currency);
  List<int> perDay(ReportPeriod p, Iterable<_Entry> es) {
    final result = List<int>.filled(p.days, 0);
    for (final e in es) {
      result[daysBetween(p.from, e.day)] += e.minor;
    }
    return result;
  }

  final entries = entriesOf(period);
  final spent = entries.where((e) => !e.isIncome).toList();
  final earned = entries.where((e) => e.isIncome).toList();
  bool happened(_Entry e) => e.day.isBefore(tomorrow);

  // Days with records.
  final firstDay = since == null || since.isBefore(period.from)
      ? period.from
      : since;
  final endDay = period.to.isBefore(tomorrow) ? period.to : tomorrow;
  final coveredDays = since == null
      ? 0
      : math.max(0, daysBetween(firstDay, endDay));

  // The previous period, up to the same day, if it was recorded from its
  // beginning. Anything less would show a rise that never happened.
  final before = period.previous;
  ReportComparison? comparison;
  var beforeSpent = const <_Entry>[];
  if (since != null && !since.isAfter(before.from) && coveredDays > 0) {
    final days = period.contains(today)
        ? math.min(before.days, coveredDays)
        : before.days;
    final all = entriesOf(before);
    bool inWindow(_Entry e) => daysBetween(before.from, e.day) < days;
    beforeSpent = all.where((e) => !e.isIncome && inWindow(e)).toList();
    comparison = ReportComparison(
      period: before,
      income: money(sum(all.where((e) => e.isIncome && inWindow(e)))),
      expense: money(sum(beforeSpent)),
      days: days,
      dailyExpense: perDay(before, all.where((e) => !e.isIncome)),
    );
  }

  Coverage coverage(DateTime from, DateTime to) {
    if (from.isAfter(today)) return Coverage.future;
    if (since == null || !since.isBefore(to)) return Coverage.none;
    return since.isAfter(from) || to.isAfter(tomorrow)
        ? Coverage.partial
        : Coverage.full;
  }

  ReportBucket bucket(DateTime from, DateTime to, {DateTime? name}) {
    bool inside(_Entry e) => !e.day.isBefore(from) && e.day.isBefore(to);
    return ReportBucket(
      from: from,
      to: to,
      name: name,
      income: money(sum(earned.where(inside))),
      expense: money(sum(spent.where(inside))),
      coverage: coverage(from, to),
    );
  }

  final months = [
    if (period.span == ReportSpan.quarter || period.span == ReportSpan.year)
      for (final m in period.months) bucket(m.from, m.to, name: m.month),
  ];
  final buckets = switch (period.span) {
    ReportSpan.year => months,
    ReportSpan.quarter => [
      for (
        var d = period.from;
        d.isBefore(period.to);
        d = _nextWeek(d, period.to)
      )
        bucket(d, _nextWeek(d, period.to)),
    ],
    ReportSpan.week || ReportSpan.month => [
      for (var i = 0; i < period.days; i++)
        bucket(
          DateTime(period.from.year, period.from.month, period.from.day + i),
          DateTime(
            period.from.year,
            period.from.month,
            period.from.day + i + 1,
          ),
        ),
    ],
  };

  List<ReportSlice> slices(
    List<_Entry> of,
    (String key, String label) Function(_Entry) keyOf, {
    List<_Entry> previous = const [],
  }) {
    final labels = <String, String>{};
    final totals = <String, int>{};
    final counts = <String, int>{};
    for (final e in of) {
      final (key, label) = keyOf(e);
      labels.putIfAbsent(key, () => label);
      totals[key] = (totals[key] ?? 0) + e.minor;
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final past = <String, int>{};
    for (final e in of.where(happened)) {
      final (key, _) = keyOf(e);
      past[key] = (past[key] ?? 0) + e.minor;
    }
    final prior = <String, int>{};
    for (final e in previous) {
      final (key, _) = keyOf(e);
      prior[key] = (prior[key] ?? 0) + e.minor;
    }
    return [
      for (final k in totals.keys)
        ReportSlice(
          labels[k]!,
          money(totals[k]!),
          counts[k]!,
          id: k,
          toDate: money(past[k] ?? 0),
          previous: comparison == null ? null : money(prior[k] ?? 0),
        ),
    ]..sort((a, b) => b.total.compareTo(a.total));
  }

  // Parts count in their whole.
  final wholes = categories.wholes;
  final accountNames = {for (final a in accounts) a.id: a.name};
  (String, String) byName(_Entry e) =>
      e.name == null ? ('', 'Sin nombre') : (foldForSearch(e.name!), e.name!);
  (String, String) byCategory(_Entry e) {
    final c = wholes[e.tx.categoryId];
    return c == null ? ('', 'Sin categoría') : (c.id, c.name);
  }

  final spentToDate = spent.where(happened).toList();
  final variable = [
    for (final e in spentToDate)
      if (e.nature == SpendNature.variable) e,
  ];

  // Weekdays: total of each over how many of them there were.
  List<Money>? weekdays;
  final weekdayTotals = List<int>.filled(7, 0);
  final weekdayDays = List.generate(7, (_) => <DateTime, int>{});
  if (coveredDays >= minDaysForWeekdays) {
    final times = List<int>.filled(7, 0);
    for (var i = 0; i < coveredDays; i++) {
      times[(firstDay.weekday - 1 + i) % 7]++;
    }
    for (final e in variable) {
      weekdayTotals[e.day.weekday - 1] += e.minor;
      weekdayDays[e.day.weekday - 1].update(
        e.day,
        (v) => v + e.minor,
        ifAbsent: () => e.minor,
      );
    }
    weekdays = [
      for (var i = 0; i < 7; i++) money(divRound(weekdayTotals[i], times[i])),
    ];
  }

  final limits = sizeLimits(currency);
  final sizes = [
    for (var i = 0; i <= limits.length; i++)
      () {
        final min = i == 0 ? 0 : limits[i - 1];
        final max = i == limits.length ? null : limits[i];
        final inBand = variable.where(
          (e) => e.minor >= min && (max == null || e.minor < max),
        );
        return SizeBand(
          money(min),
          max == null ? null : money(max),
          money(sum(inBand)),
          inBand.length,
        );
      }(),
  ];

  final largest = [
    for (final e in spentToDate)
      if (e.nature != SpendNature.installment) e,
  ]..sort((a, b) => b.minor.compareTo(a.minor));

  final daily = perDay(period, spent);
  var noSpend = 0;
  var run = 0;
  var longest = 0;
  final offset = daysBetween(period.from, firstDay);
  for (var i = offset; i < offset + coveredDays; i++) {
    if (daily[i] == 0) {
      noSpend++;
      run++;
      longest = math.max(longest, run);
    } else {
      run = 0;
    }
  }

  // What is spent (with the installments still to fall), plus the variable
  // pace for the days left, plus the fixed payments still to come.
  Money? projected;
  final needed = period.span == ReportSpan.year
      ? minDaysToProjectYear
      : minDaysToProject;
  if (period.contains(today) && coveredDays >= needed) {
    final left = daysBetween(tomorrow, period.to);
    final refs = {for (final t in confirmed) ?t.externalRef};
    var fixed = 0;
    for (final m in period.calendarMonths) {
      for (final r in recurring) {
        final due = r.dueIn(m);
        if (r.active &&
            !r.isIncome &&
            r.amount.currency == currency &&
            due.isAfter(today) &&
            period.contains(due) &&
            !refs.contains(r.refFor(due))) {
          fixed += r.amount.minorUnits;
        }
      }
      for (final a in accounts) {
        final fee = a.loanInstallment;
        final day = a.paymentDay;
        if (a.kind != AccountKind.loan || fee == null || day == null) continue;
        final due = dayIn(m, day);
        if (fee.currency == currency &&
            due.isAfter(today) &&
            period.contains(due)) {
          fixed += fee.minorUnits;
        }
      }
    }
    projected = money(
      sum(spent) + fixed + divRound(sum(variable) * left, coveredDays),
    );
  }

  final closed = months.where((m) => m.coverage == Coverage.full).toList();
  final monthlyAverage = closed.isEmpty
      ? null
      : money(
          divRound(
            closed.fold(0, (s, m) => s + m.expense.minorUnits),
            closed.length,
          ),
        );

  final other = _otherFlows(confirmed, period, currency, accounts);
  final categorySlices = slices(spent, byCategory, previous: beforeSpent);
  final merchantSlices = slices(spent, byName, previous: beforeSpent);
  final expense = sum(spent);
  final income = sum(earned);

  final findings = <Finding>[
    if (period.span == ReportSpan.month || period.span == ReportSpan.week)
      ?_incomeJustBefore(confirmed, period, currency, income, expense),
    if (other.lent.minorUnits > expense && expense > 0)
      Finding(FindingKind.lentMoreThanSpent, amount: other.lent),
    if (comparison != null) ?_categoryUp(spentToDate, beforeSpent, byCategory),
    if (weekdays != null)
      ?_weekday(weekdays, weekdayDays, sum(variable), coveredDays),
    // With a couple of purchases any category is most of the spending.
    if (spent.length >= 5) ?_topCategory(categorySlices, expense),
    ?_frequent(slices(variable, byName)),
    if (sizes.first.count >= 8)
      Finding(
        FindingKind.smallPurchases,
        count: sizes.first.count,
        amount: sizes.first.total,
      ),
    ?_fewLarge(largest, sum(spentToDate)),
    ?_uncategorized(spent, wholes, expense),
  ];

  return Report(
    period: period,
    today: today,
    currency: currency,
    trackedSince: since,
    income: money(income),
    expense: money(expense),
    expenseToDate: money(sum(spentToDate)),
    incomeToDate: money(sum(earned.where(happened))),
    coveredDays: coveredDays,
    comparison: comparison,
    buckets: buckets,
    months: months,
    dailyExpense: daily,
    byNature: {
      for (final n in SpendNature.values)
        n: money(sum(spent.where((e) => e.nature == n))),
    },
    categories: categorySlices,
    merchants: merchantSlices,
    accounts: slices(spent, (e) {
      final name = accountNames[e.tx.accountId];
      return name == null ? ('', 'Sin cuenta') : (e.tx.accountId!, name);
    }, previous: beforeSpent),
    incomeSources: slices(earned, byName),
    weekdays: weekdays,
    sizes: sizes,
    largest: [for (final e in largest.take(5)) e.original],
    noSpendDays: noSpend,
    longestNoSpend: longest,
    projectedExpense: projected,
    monthlyAverage: monthlyAverage,
    other: other,
    otherCurrencyCount: confirmed
        .where(
          (t) =>
              t.amount.currency != currency &&
              !t.isTransfer &&
              t.loan == null &&
              period.contains(dayOf(t.occurredAt)),
        )
        .length,
    findings: findings,
  );
}

/// The Monday after [d], or [end] if it comes first.
DateTime _nextWeek(DateTime d, DateTime end) {
  final monday = DateTime(d.year, d.month, d.day + 8 - d.weekday);
  return monday.isAfter(end) ? end : monday;
}

OtherFlows _otherFlows(
  List<Transaction> confirmed,
  ReportPeriod period,
  Currency currency,
  Iterable<Account> accounts,
) {
  final savings = {
    for (final a in accounts)
      if (a.kind == AccountKind.savings || a.kind == AccountKind.contribution)
        a.id,
  };
  final cards = {
    for (final a in accounts)
      if (a.kind == AccountKind.credit) a.id,
  };
  var saved = 0;
  var withdrawn = 0;
  var cardPaid = 0;
  var lent = 0;
  var repaid = 0;
  for (final t in confirmed) {
    if (t.amount.currency != currency ||
        !period.contains(dayOf(t.occurredAt))) {
      continue;
    }
    final minor = t.amount.minorUnits;
    // Without an account it is an old debt written down, not money that
    // left now.
    if (t.loan != null) {
      if (t.accountId == null) continue;
      if (t.loan == LoanRole.lent) lent += minor;
      if (t.loan == LoanRole.repaid) repaid += minor;
      continue;
    }
    final from = savings.contains(t.accountId);
    final to = savings.contains(t.toAccountId);
    switch (t.direction) {
      case TransactionDirection.transfer:
        if (to && !from) saved += minor;
        if (from && !to) withdrawn += minor;
        if (cards.contains(t.toAccountId)) cardPaid += minor;
      case TransactionDirection.income:
        if (from) saved += minor;
      case TransactionDirection.expense:
        if (from) withdrawn += minor;
    }
  }
  return OtherFlows(
    saved: Money(saved, currency),
    withdrawn: Money(withdrawn, currency),
    cardPaid: Money(cardPaid, currency),
    lent: Money(lent, currency),
    repaid: Money(repaid, currency),
  );
}

/// A salary that arrives a day or two before the month it pays for makes
/// that month look worse than it was.
Finding? _incomeJustBefore(
  List<Transaction> confirmed,
  ReportPeriod period,
  Currency currency,
  int income,
  int expense,
) {
  if (income >= expense) return null;
  final from = DateTime(
    period.from.year,
    period.from.month,
    period.from.day - 3,
  );
  Transaction? best;
  for (final t in confirmed) {
    final d = dayOf(t.occurredAt);
    if (t.direction != TransactionDirection.income ||
        !t.countsInTotals ||
        t.amount.currency != currency ||
        d.isBefore(from) ||
        !d.isBefore(period.from)) {
      continue;
    }
    if (best == null || t.amount.compareTo(best.amount) > 0) best = t;
  }
  return best == null || best.amount.minorUnits <= income
      ? null
      : Finding(
          FindingKind.incomeJustBefore,
          amount: best.amount,
          day: dayOf(best.occurredAt),
        );
}

Finding? _categoryUp(
  List<_Entry> spent,
  List<_Entry> before,
  (String, String) Function(_Entry) byCategory,
) {
  final now = <String, int>{};
  final labels = <String, String>{};
  final prior = <String, int>{};
  var total = 0;
  for (final e in spent) {
    final (k, label) = byCategory(e);
    if (k.isEmpty) continue;
    labels[k] = label;
    now[k] = (now[k] ?? 0) + e.minor;
    total += e.minor;
  }
  for (final e in before) {
    final (k, _) = byCategory(e);
    prior[k] = (prior[k] ?? 0) + e.minor;
  }
  String? best;
  var most = 0;
  for (final k in now.keys) {
    final was = prior[k] ?? 0;
    final more = now[k]! - was;
    if (was > 0 && more * 4 >= was && more * 20 >= total && more > most) {
      best = k;
      most = more;
    }
  }
  return best == null
      ? null
      : Finding(
          FindingKind.categoryUp,
          label: labels[best],
          amount: Money(most, spent.first.tx.amount.currency),
          pct: percentOf(most, prior[best]!),
        );
}

Finding? _weekday(
  List<Money> averages,
  List<Map<DateTime, int>> spendDays,
  int total,
  int days,
) {
  if (total == 0) return null;
  var top = 0;
  for (var i = 1; i < 7; i++) {
    if (averages[i].compareTo(averages[top]) > 0) top = i;
  }
  // As a percent of the average day, in integers.
  final pct = divRound(averages[top].minorUnits * days * 100, total);
  // One big purchase on a Friday is not a habit of Fridays: it must hold
  // without its largest day. A weekday comes once every seven.
  final amounts = spendDays[top].values.toList()..sort();
  final rest = amounts.take(math.max(0, amounts.length - 1));
  final others = math.max(1, days ~/ 7 - 1);
  final usual = divRound(rest.fold(0, (s, v) => s + v), others);
  return pct < 150 || usual * days * 100 < total * 150
      ? null
      : Finding(
          FindingKind.weekday,
          weekday: top + 1,
          amount: averages[top],
          pct: pct,
        );
}

Finding? _topCategory(List<ReportSlice> categories, int expense) {
  final known = categories.where((c) => c.label != 'Sin categoría');
  if (known.isEmpty) return null;
  final pct = percentOf(known.first.total.minorUnits, expense) ?? 0;
  return pct < 35
      ? null
      : Finding(
          FindingKind.topCategory,
          label: known.first.label,
          amount: known.first.total,
          pct: pct,
        );
}

Finding? _frequent(List<ReportSlice> merchants) {
  ReportSlice? top;
  for (final m in merchants) {
    if (m.label != 'Sin nombre' && m.count > (top?.count ?? 3)) top = m;
  }
  return top == null
      ? null
      : Finding(
          FindingKind.frequentMerchant,
          label: top.label,
          count: top.count,
          amount: top.total,
        );
}

Finding? _fewLarge(List<_Entry> largest, int total) {
  if (largest.length < 10) return null;
  final sum = largest.take(3).fold(0, (s, e) => s + e.minor);
  final pct = percentOf(sum, total) ?? 0;
  return pct < 50
      ? null
      : Finding(
          FindingKind.fewLargePurchases,
          count: 3,
          pct: pct,
          amount: Money(sum, largest.first.tx.amount.currency),
        );
}

Finding? _uncategorized(
  List<_Entry> spent,
  Map<String, Category> known,
  int expense,
) {
  final without = spent.where((e) => !known.containsKey(e.tx.categoryId));
  final pct = percentOf(without.fold(0, (s, e) => s + e.minor), expense) ?? 0;
  return pct < 10
      ? null
      : Finding(FindingKind.uncategorized, pct: pct, count: without.length);
}
