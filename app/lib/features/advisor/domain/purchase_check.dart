import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/account_portfolio.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';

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

  Currency get currency => available.currency;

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
  });

  final Money price;
  final Verdict verdict;
  final MoneyOutlook outlook;

  /// The most that can be spent today; negative when already short.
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

PurchaseCheck checkPurchase(Money price, MoneyOutlook outlook) {
  final sameCurrency = price.currency == outlook.currency;
  final canSpend = outlook.lowestFrom(0);
  PurchaseCheck answer(
    Verdict verdict, {
    DateTime? waitUntil,
    bool touchesGoals = false,
  }) => PurchaseCheck(
    price: price,
    verdict: verdict,
    outlook: outlook,
    canSpend: canSpend,
    waitUntil: waitUntil,
    touchesGoals: touchesGoals,
  );

  if (!sameCurrency || outlook.gaps.contains(DataGap.noSpendableAccount)) {
    return answer(Verdict.unknown);
  }
  final spare = canSpend.minorUnits - price.minorUnits;
  if (spare >= outlook.goalsPerMonth.minorUnits) return answer(Verdict.yes);
  if (spare >= 0) return answer(Verdict.wait, touchesGoals: true);
  for (final d in outlook.dues) {
    if (!d.income || d.amount.currency != outlook.currency) continue;
    final day = d.daysLeft(outlook.today);
    if (outlook.lowestFrom(day).minorUnits >= price.minorUnits) {
      return answer(Verdict.wait, waitUntil: d.due);
    }
  }
  return answer(Verdict.no);
}
