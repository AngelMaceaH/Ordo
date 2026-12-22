import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/money_month.dart';

/// A spending bucket (merchant or account) with its total and count.
@immutable
final class SpendBucket {
  const SpendBucket(this.label, this.total, this.count);

  final String label;
  final Money total;
  final int count;
}

/// KPIs of one month in one currency. All money math is in integer minor
/// units; only confirmed transactions count.
@immutable
final class MonthInsights {
  const MonthInsights({
    required this.currency,
    required this.income,
    required this.expense,
    required this.daysInMonth,
    required this.daysElapsed,
    required this.dailyExpense,
    required this.topMerchants,
    required this.byAccount,
    required this.previousExpense,
    required this.count,
  });

  final Currency currency;
  final Money income;
  final Money expense;
  final int daysInMonth;

  /// Days of the month that have passed (all of them for a past month).
  final int daysElapsed;

  /// Expense minor units per day of the month (index 0 = its first day).
  final List<int> dailyExpense;
  final List<SpendBucket> topMerchants;
  final List<SpendBucket> byAccount;

  /// Expenses of the month before, if it had any data.
  final Money? previousExpense;
  final int count;

  Money get net => income - expense;

  /// Share of income kept, in whole percent; null without income.
  int? get savingsRatePct => income.minorUnits == 0
      ? null
      : _roundDiv(net.minorUnits * 100, income.minorUnits);

  /// Average expense per elapsed day.
  Money get dailyAverage => Money(
    daysElapsed == 0 ? 0 : _roundDiv(expense.minorUnits, daysElapsed),
    currency,
  );

  /// Expense at the end of the month if the daily pace holds.
  Money get projectedExpense => daysElapsed >= daysInMonth || daysElapsed == 0
      ? expense
      : Money(
          _roundDiv(expense.minorUnits * daysInMonth, daysElapsed),
          currency,
        );

  /// Expense change vs the previous month, in whole percent.
  int? get expenseChangePct {
    final prev = previousExpense?.minorUnits ?? 0;
    if (prev == 0) return null;
    return _roundDiv((expense.minorUnits - prev) * 100, prev);
  }
}

/// Integer division rounded half away from zero.
int _roundDiv(int a, int b) {
  final q = (a.abs() * 2 + b.abs()) ~/ (b.abs() * 2);
  return (a < 0) != (b < 0) ? -q : q;
}

/// Builds the KPIs of the month starting at [month] from its transactions
/// and the previous month's. [now] decides how many days have passed. The
/// month is the calendar's unless [period] says when it starts and ends.
MonthInsights computeInsights({
  required DateTime month,
  required DateTime now,
  required Currency currency,
  required Iterable<Transaction> transactions,
  required Iterable<Transaction> previous,
  MoneyMonth? period,
  Map<String, String> accountNames = const {},
  int topN = 5,
}) {
  final range = period ?? MoneyMonth.calendar(month);
  final daysInMonth = range.days;
  final daysElapsed = (daysBetween(range.from, dayOf(now)) + 1).clamp(
    0,
    daysInMonth,
  );

  bool counts(Transaction t) =>
      t.status == TransactionStatus.confirmed &&
      t.countsInTotals &&
      t.amount.currency == currency;

  var income = 0;
  var expense = 0;
  var count = 0;
  final daily = List<int>.filled(daysInMonth, 0);
  final merchants = <String, (int, int)>{};
  final accounts = <String, (int, int)>{};
  for (final t in transactions.where(counts)) {
    count++;
    final minor = t.amount.minorUnits;
    if (t.direction == TransactionDirection.income) {
      income += minor;
      continue;
    }
    expense += minor;
    final day = dayOf(t.occurredAt);
    if (range.contains(day)) daily[daysBetween(range.from, day)] += minor;
    final merchant = (t.merchant?.trim().isNotEmpty ?? false)
        ? t.merchant!.trim()
        : 'Sin nombre';
    final m = merchants[merchant] ?? (0, 0);
    merchants[merchant] = (m.$1 + minor, m.$2 + 1);
    final account = accountNames[t.accountId] ?? 'Sin cuenta';
    final a = accounts[account] ?? (0, 0);
    accounts[account] = (a.$1 + minor, a.$2 + 1);
  }

  List<SpendBucket> top(Map<String, (int, int)> m, int n) {
    final list = [
      for (final e in m.entries)
        SpendBucket(e.key, Money(e.value.$1, currency), e.value.$2),
    ]..sort((a, b) => b.total.minorUnits.compareTo(a.total.minorUnits));
    return list.take(n).toList();
  }

  final prev = previous
      .where(counts)
      .where((t) => t.direction == TransactionDirection.expense)
      .fold(0, (sum, t) => sum + t.amount.minorUnits);
  final hadPrevious = previous.any(counts);

  return MonthInsights(
    currency: currency,
    income: Money(income, currency),
    expense: Money(expense, currency),
    daysInMonth: daysInMonth,
    daysElapsed: daysElapsed,
    dailyExpense: daily,
    topMerchants: top(merchants, topN),
    byAccount: top(accounts, accounts.length),
    previousExpense: hadPrevious ? Money(prev, currency) : null,
    count: count,
  );
}

/// A scheduled loan payment.
@immutable
final class UpcomingPayment {
  const UpcomingPayment(this.account, this.due, this.amount);

  final Account account;
  final DateTime due;
  final Money amount;

  int daysLeft(DateTime now) =>
      due.difference(DateTime(now.year, now.month, now.day)).inDays;
}

/// Next due date of every account with a loan installment, soonest first.
/// A payment day past the month's end falls on its last day.
List<UpcomingPayment> upcomingPayments(
  Iterable<Account> accounts,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  DateTime dueIn(int year, int month, int day) {
    final last = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day > last ? last : day);
  }

  final list = <UpcomingPayment>[
    for (final a in accounts)
      if (a.loanInstallment case final amount? when a.paymentDay != null)
        UpcomingPayment(
          a,
          () {
            final thisMonth = dueIn(now.year, now.month, a.paymentDay!);
            return thisMonth.isBefore(today)
                ? dueIn(now.year, now.month + 1, a.paymentDay!)
                : thisMonth;
          }(),
          amount,
        ),
  ]..sort((a, b) => a.due.compareTo(b.due));
  return list;
}
