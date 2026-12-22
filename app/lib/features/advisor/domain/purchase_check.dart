import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/account_portfolio.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/reports/domain/report_period.dart';

/// Days ahead a purchase is checked against.
const int advisorDays = 31;

/// Days without any movement after which the data may be out of date.
const int staleAfterDays = 7;

enum Verdict {
  /// Fits, with every known payment covered.
  yes,

  /// Fits later, or only by touching what the goals need.
  wait,
  no,

  /// Not enough data to say.
  unknown,
}

/// What makes the answer less certain.
enum DataGap {
  noSpendableAccount,
  otherCurrency,
  balanceNotSet,
  pendingReview,
  stale,
  noRecurringIncome,
  noSpendingHistory,
}

/// What is left in a category's budget this month; negative when over it.
typedef BudgetLeft = ({String category, Money left});

/// The user's money over the next [advisorDays] days. Every figure the
/// answer uses is worked out here, never by the AI.
@immutable
final class MoneyOutlook {
  const MoneyOutlook({
    required this.today,
    required this.available,
    required this.pendingExpenses,
    required this.dues,
    required this.everydayPerMonth,
    required this.goalsPerMonth,
    required this.budgets,
    required this.gaps,
    this.monthly = const [],
  });

  final DateTime today;

  /// Debit and cash. Savings and contributions are not spending money.
  final Money available;

  /// Captured expenses the user has not confirmed: not in [available] yet.
  final Money pendingExpenses;

  /// Payments and recurring income ahead, soonest first.
  final List<DueItem> dues;

  /// Usual spending in 30 days besides the recurring payments.
  final Money everydayPerMonth;

  /// What the goals with a date need each month.
  final Money goalsPerMonth;
  final List<BudgetLeft> budgets;
  final Set<DataGap> gaps;

  /// Every payment and income that repeats each month, with its next date
  /// (which may already be paid, and so not in [dues]).
  final List<DueItem> monthly;

  Currency get currency => available.currency;

  Money get fixedIncome => _sumMonthly(income: true);
  Money get fixedPayments => _sumMonthly(income: false);

  /// What is left of a usual month; negative when it does not cover itself.
  Money get monthlyLeft => fixedIncome - fixedPayments - everydayPerMonth;

  Money _sumMonthly({required bool income}) => Money(
    monthly
        .where((d) => d.income == income && d.amount.currency == currency)
        .fold(0, (sum, d) => sum + d.amount.minorUnits),
    currency,
  );

  Money get committed => _sum(income: false);
  Money get expectedIncome => _sum(income: true);

  Money _sum({required bool income}) => Money(
    dues
        .where((d) => d.income == income && d.amount.currency == currency)
        .fold(0, (sum, d) => sum + d.amount.minorUnits),
    currency,
  );

  /// The least money there will be from day [from] (0 is today) to the end:
  /// the most that can be spent that day with every payment still covered.
  /// Payments of a day go before its income.
  Money lowestFrom(int from) {
    final start = available.minorUnits - pendingExpenses.minorUnits;
    int? lowest;
    for (var day = from; day <= advisorDays; day++) {
      // Payments and usual spending up to [day]; income up to the day
      // before, except the income that opens the period.
      var money = start - everydayPerMonth.minorUnits * day ~/ 30;
      for (final d in dues) {
        if (d.amount.currency != currency) continue;
        final left = d.daysLeft(today);
        if (d.income) {
          if (left < day || left == from) money += d.amount.minorUnits;
        } else if (left <= day) {
          money -= d.amount.minorUnits;
        }
      }
      if (lowest == null || money < lowest) lowest = money;
    }
    return Money(lowest ?? start, currency);
  }
}

/// The money of [MoneyOutlook] carried years ahead: what repeats each month
/// keeps repeating, and the usual spending stays the same. Savings, raises
/// and the last installment of a loan are not known, so it is an estimate.
final class MoneyForecast {
  MoneyForecast(this.outlook)
    : _money = List.filled(_days, 0),
      _income = List.filled(_days, 0) {
    final currency = outlook.currency;
    final paid = List<int>.filled(_days, 0);
    void add(DateTime due, DueItem d) {
      final day = daysBetween(outlook.today, due);
      if (day >= _days || d.amount.currency != currency) return;
      // What is overdue is still to be paid.
      final at = day < 0 ? 0 : day;
      (d.income ? _income : paid)[at] += d.amount.minorUnits;
    }

    for (final d in outlook.dues) {
      add(d.due, d);
    }
    for (final d in outlook.monthly) {
      final pending = d.due.difference(outlook.today).inDays >= advisorDays;
      for (var m = pending ? 0 : 1; m <= _months; m++) {
        add(dayIn(DateTime(d.due.year, d.due.month + m), d.due.day), d);
      }
    }
    final start =
        outlook.available.minorUnits - outlook.pendingExpenses.minorUnits;
    var flows = 0;
    for (var day = 0; day < _days; day++) {
      flows -= paid[day];
      _money[day] =
          start + flows - outlook.everydayPerMonth.minorUnits * day ~/ 30;
      flows += _income[day];
    }
  }

  static const int _months = 60;
  static const int _days = _months * 30;

  /// The last day it can tell something about.
  static DateTime lastDay(DateTime today) => DateTime(
    today.year,
    today.month,
    today.day + _days - advisorDays - 1,
  );

  final MoneyOutlook outlook;

  /// Minor units at the end of each day from today, before its income.
  final List<int> _money;
  final List<int> _income;

  /// The most that can be spent on [date] with the month after it covered.
  Money canSpendOn(DateTime date) {
    final from = daysBetween(outlook.today, date).clamp(
      0,
      _days - advisorDays - 1,
    );
    var lowest = _money[from] + _income[from];
    for (var day = from + 1; day <= from + advisorDays; day++) {
      if (_money[day] < lowest) lowest = _money[day];
    }
    return Money(lowest, outlook.currency);
  }

  /// First month after [after] in which [price] fits; null when it doesn't
  /// in the years ahead, or without a fixed income to count on.
  DateTime? monthFor(Money price, DateTime after) {
    if (outlook.gaps.contains(DataGap.noRecurringIncome)) return null;
    final last = lastDay(outlook.today);
    for (
      var month = DateTime(after.year, after.month + 1);
      month.isBefore(last);
      month = DateTime(month.year, month.month + 1)
    ) {
      if (canSpendOn(month).minorUnits >= price.minorUnits) return month;
    }
    return null;
  }
}

/// The answer to "can I buy this?".
@immutable
final class PurchaseCheck {
  const PurchaseCheck({
    required this.price,
    required this.verdict,
    required this.outlook,
    required this.canSpend,
    this.waitUntil,
    this.touchesGoals = false,
    this.on,
    this.reachedIn,
  });

  final Money price;
  final Verdict verdict;
  final MoneyOutlook outlook;

  /// The day of the purchase; null for today.
  final DateTime? on;

  /// When it does not fit: the month in which it would, at the usual pace.
  final DateTime? reachedIn;

  /// The most that can be spent that day; negative when already short.
  final Money canSpend;

  /// Payday from which it fits.
  final DateTime? waitUntil;
  final bool touchesGoals;

  /// What is left of [canSpend] after buying it.
  Money get leftAfter => canSpend - price;
}

/// Puts together the outlook in [currency]. [dues] come from `dueSoon`;
/// [recentTxs] include the ones pending review.
MoneyOutlook moneyOutlook({
  required DateTime today,
  required Currency currency,
  required List<Account> accounts,
  required Map<String, Money> balances,
  required List<DueItem> dues,
  required List<Transaction> recentTxs,
  required Money? monthlySpend,
  required Money recurringExpenses,
  required bool hasRecurringIncome,
  required Money goalsPerMonth,
  required List<BudgetLeft> budgets,
  List<DueItem> monthly = const [],
}) {
  final spendable = [
    for (final a in accounts)
      if (a.currency == currency && Holding.of(a.kind) == Holding.available) a,
  ];
  final pending = recentTxs.where(
    (t) => t.status == TransactionStatus.pendingReview,
  );
  final usual = (monthlySpend?.minorUnits ?? 0) - recurringExpenses.minorUnits;
  DateTime? newest;
  for (final d in [
    for (final t in recentTxs) t.occurredAt,
    for (final a in accounts) ?a.balanceAt,
  ]) {
    if (!d.isAfter(today) && (newest == null || d.isAfter(newest))) newest = d;
  }
  return MoneyOutlook(
    today: today,
    // An overdrawn account takes from the others.
    available: Money(
      spendable.fold(0, (sum, a) => sum + (balances[a.id]?.minorUnits ?? 0)),
      currency,
    ),
    pendingExpenses: Money(
      pending
          .where(
            (t) =>
                t.direction == TransactionDirection.expense &&
                t.amount.currency == currency,
          )
          .fold(0, (sum, t) => sum + t.amount.minorUnits),
      currency,
    ),
    dues: dues,
    monthly: monthly,
    everydayPerMonth: Money(usual > 0 ? usual : 0, currency),
    goalsPerMonth: goalsPerMonth,
    budgets: budgets,
    gaps: {
      if (spendable.isEmpty) DataGap.noSpendableAccount,
      if (dues.any((d) => !d.income && d.amount.currency != currency))
        DataGap.otherCurrency,
      if (spendable.any((a) => a.balance == null)) DataGap.balanceNotSet,
      if (pending.isNotEmpty) DataGap.pendingReview,
      if (newest == null || today.difference(newest).inDays > staleAfterDays)
        DataGap.stale,
      if (!hasRecurringIncome) DataGap.noRecurringIncome,
      if (monthlySpend == null) DataGap.noSpendingHistory,
    },
  );
}

/// Whether [price] fits today, or on the day [on].
PurchaseCheck checkPurchase(
  Money price,
  MoneyOutlook outlook, {
  DateTime? on,
}) {
  final later = on != null && daysBetween(outlook.today, on) > 0;
  final forecast = MoneyForecast(outlook);
  final canSpend = later ? forecast.canSpendOn(on) : outlook.lowestFrom(0);
  PurchaseCheck answer(
    Verdict verdict, {
    DateTime? waitUntil,
    DateTime? reachedIn,
    bool touchesGoals = false,
  }) => PurchaseCheck(
    price: price,
    verdict: verdict,
    outlook: outlook,
    canSpend: canSpend,
    waitUntil: waitUntil,
    touchesGoals: touchesGoals,
    on: later ? on : null,
    reachedIn: reachedIn,
  );

  if (price.currency != outlook.currency ||
      outlook.gaps.contains(DataGap.noSpendableAccount)) {
    return answer(Verdict.unknown);
  }
  final spare = canSpend.minorUnits - price.minorUnits;
  // By a later day, the goals have needed their part of every month.
  final months = later
      ? (on.year - outlook.today.year) * 12 + on.month - outlook.today.month + 1
      : 1;
  if (spare >= outlook.goalsPerMonth.minorUnits * months) {
    return answer(Verdict.yes);
  }
  if (spare >= 0) return answer(Verdict.wait, touchesGoals: true);
  if (!later) {
    for (final d in outlook.dues) {
      if (!d.income || d.amount.currency != outlook.currency) continue;
      final day = d.daysLeft(outlook.today);
      if (outlook.lowestFrom(day).minorUnits >= price.minorUnits) {
        return answer(Verdict.wait, waitUntil: d.due);
      }
    }
  }
  return answer(
    Verdict.no,
    reachedIn: forecast.monthFor(price, later ? on : outlook.today),
  );
}
