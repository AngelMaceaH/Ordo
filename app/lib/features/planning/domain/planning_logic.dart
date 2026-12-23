import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/money_month.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// [day] of the month of [month], or its last day when shorter.
DateTime dayIn(DateTime month, int day) {
  final last = DateTime(month.year, month.month + 1, 0).day;
  return DateTime(month.year, month.month, day > last ? last : day);
}

/// Where a credit card stands in its monthly cycle.
final class CardCycle {
  const CardCycle({required this.due, this.lastClose, this.nextClose});

  /// Next statement due date (on or after today).
  final DateTime due;

  /// Last statement close (corte) on or before today, when known.
  final DateTime? lastClose;

  /// Next statement close after today, when known.
  final DateTime? nextClose;

  int daysLeft(DateTime today) => due.difference(_day(today)).inDays;
}

/// The cycle of a credit card with a payment day, or null without one.
/// The amount due is the one of the last closed statement: its due date is
/// the first payment day after that close. Once that date has passed, the
/// next statement's due date applies.
CardCycle? cardCycle(Account card, DateTime today) {
  final payDay = card.paymentDay;
  if (card.kind != AccountKind.credit || payDay == null) return null;
  final t = _day(today);
  DateTime firstPayAfter(DateTime d) {
    final same = dayIn(d, payDay);
    return same.isAfter(d)
        ? same
        : dayIn(DateTime(d.year, d.month + 1), payDay);
  }

  final closeDay = card.statementDay;
  if (closeDay == null) {
    final same = dayIn(t, payDay);
    return CardCycle(
      due: same.isBefore(t)
          ? dayIn(DateTime(t.year, t.month + 1), payDay)
          : same,
    );
  }
  final thisClose = dayIn(t, closeDay);
  final lastClose = thisClose.isAfter(t)
      ? dayIn(DateTime(t.year, t.month - 1), closeDay)
      : thisClose;
  final nextClose = dayIn(
    DateTime(lastClose.year, lastClose.month + 1),
    closeDay,
  );
  var due = firstPayAfter(lastClose);
  if (due.isBefore(t)) due = firstPayAfter(nextClose);
  return CardCycle(due: due, lastClose: lastClose, nextClose: nextClose);
}

/// Spending of a month that counts in its totals (see
/// `Transaction.countsInTotals`), by category id (null: uncategorized),
/// in [currency]. [monthTxs] are the month's confirmed movements with
/// installments already spread.
Map<String?, int> spendByCategory(
  Iterable<Transaction> monthTxs,
  Currency currency,
) {
  final result = <String?, int>{};
  for (final t in monthTxs) {
    if (t.direction != TransactionDirection.expense ||
        !t.countsInTotals ||
        t.status != TransactionStatus.confirmed ||
        t.amount.currency != currency) {
      continue;
    }
    result[t.categoryId] = (result[t.categoryId] ?? 0) + t.amount.minorUnits;
  }
  return result;
}

/// Whether [t] is spending that breaks a no-spend day.
bool isCountedSpend(Transaction t) =>
    t.direction == TransactionDirection.expense &&
    t.countsInTotals &&
    t.status == TransactionStatus.confirmed;

/// Days in a row without counted spending, ending today (or yesterday when
/// today already has spending). Capped at [maxDays].
int noSpendStreak(
  Iterable<Transaction> txs,
  DateTime today, {
  int maxDays = 60,
}) {
  final spendDays = {
    for (final t in txs)
      if (isCountedSpend(t)) _day(t.occurredAt.toLocal()),
  };
  var d = _day(today);
  if (spendDays.contains(d)) d = d.subtract(const Duration(days: 1));
  var n = 0;
  while (n < maxDays && !spendDays.contains(d)) {
    n++;
    d = DateTime(d.year, d.month, d.day - 1);
  }
  return n;
}

/// Monday of the week of [d].
DateTime weekStart(DateTime d) {
  final day = _day(d);
  return DateTime(day.year, day.month, day.day - (day.weekday - 1));
}

/// A weekly or monthly challenge, as the server checks it
/// (`public.claim_challenge`).
enum Challenge {
  noCardWeek(
    'no_card_week',
    'Semana sin tarjeta',
    'No uses la tarjeta de crédito en toda la semana',
    50,
    weekly: true,
  ),
  noSpend3(
    'no_spend_3',
    '3 días sin gastar',
    'Al menos 3 días de la semana sin gastos',
    40,
    weekly: true,
  ),
  save10(
    'save_10',
    'Ahorra el 10 %',
    'Gasta como máximo el 90 % de lo que ganas en el mes',
    150,
    weekly: false,
  ),
  underBudget(
    'under_budget',
    'Dentro del presupuesto',
    'Ninguna categoría pasa su presupuesto en el mes',
    150,
    weekly: false,
  ),
  savings4(
    'savings_4',
    '4 depósitos al ahorro',
    'Mete dinero a tus cuentas de ahorro 4 veces en el mes',
    100,
    weekly: false,
  );

  const Challenge(
    this.code,
    this.title,
    this.description,
    this.xp, {
    required this.weekly,
  });

  final String code;
  final String title;
  final String description;
  final int xp;
  final bool weekly;

  /// The last finished period before the running one, as the server names it:
  /// the Monday of the week, or day 1 of the month the user's month is named
  /// after.
  DateTime lastFinished(MoneyMonths months) {
    if (!weekly) return months.previous(months.current).month;
    final week = weekStart(months.today);
    return DateTime(week.year, week.month, week.day - 7);
  }
}

/// How a challenge is going in the running period, from the movements in it.
final class ChallengeProgress {
  const ChallengeProgress(this.value, this.goal, {required this.failed});

  /// Done so far and needed, in the challenge's own unit.
  final int value;
  final int goal;

  /// Cannot be met any more this period.
  final bool failed;

  bool get met => !failed && value >= goal;
  double get fraction => goal == 0 ? 0 : (value / goal).clamp(0, 1);
}

/// [periodTxs]: confirmed movements of the period (installments spread for
/// monthly ones). [creditIds] and [savingsIds]: accounts by kind (savings
/// includes contributions). [budgets]: category id → limit, HNL. [wholeOf]:
/// category id → its main category, whose limit it counts in too.
ChallengeProgress challengeProgress(
  Challenge c, {
  required DateTime today,
  required List<Transaction> periodTxs,
  required Set<String> creditIds,
  required Set<String> savingsIds,
  required Map<String, int> budgets,
  Map<String, String> wholeOf = const {},
}) {
  // Days of the week so far, for the weekly ones.
  final start = weekStart(today);
  final elapsedEnd = DateTime(today.year, today.month, today.day + 1);
  switch (c) {
    case Challenge.noCardWeek:
      final used = periodTxs.any(
        (x) =>
            x.direction == TransactionDirection.expense &&
            creditIds.contains(x.accountId),
      );
      final days = elapsedEnd.difference(start).inDays.clamp(0, 7);
      return ChallengeProgress(used ? 0 : days, 7, failed: used);
    case Challenge.noSpend3:
      final spendDays = {
        for (final x in periodTxs)
          if (isCountedSpend(x)) _day(x.occurredAt.toLocal()),
      };
      var free = 0;
      for (
        var d = start;
        d.isBefore(elapsedEnd);
        d = DateTime(d.year, d.month, d.day + 1)
      ) {
        if (!spendDays.contains(d)) free++;
      }
      return ChallengeProgress(free, 3, failed: false);
    case Challenge.save10:
      var income = 0;
      var expense = 0;
      for (final x in periodTxs) {
        if (!x.countsInTotals || x.amount.currency != Currency.hnl) continue;
        if (x.direction == TransactionDirection.income) {
          income += x.amount.minorUnits;
        }
        if (x.direction == TransactionDirection.expense) {
          expense += x.amount.minorUnits;
        }
      }
      // Percent saved, 10 needed.
      final pct = income <= 0 ? 0 : ((income - expense) * 100 ~/ income);
      return ChallengeProgress(pct < 0 ? 0 : pct, 10, failed: false);
    case Challenge.underBudget:
      final spend = spendByCategory(periodTxs, Currency.hnl);
      final over = budgets.entries
          .where(
            (b) =>
                spend.entries
                    .where((e) => e.key == b.key || wholeOf[e.key] == b.key)
                    .fold(0, (sum, e) => sum + e.value) >
                b.value,
          )
          .length;
      return ChallengeProgress(
        budgets.length - over,
        budgets.length,
        failed: budgets.isEmpty || over > 0,
      );
    case Challenge.savings4:
      final deposits = periodTxs
          .where(
            (x) =>
                x.loan == null &&
                ((x.direction == TransactionDirection.income &&
                        savingsIds.contains(x.accountId)) ||
                    (x.isTransfer && savingsIds.contains(x.toAccountId))),
          )
          .length;
      return ChallengeProgress(deposits, 4, failed: false);
  }
}

/// Monthly amount to save to reach [target] from [now] by [date].
Money? monthlyToReach(Money target, Money now, DateTime? date, DateTime today) {
  if (date == null) return null;
  final left = target.minorUnits - now.minorUnits;
  if (left <= 0) return Money(0, target.currency);
  final months = (date.year - today.year) * 12 + date.month - today.month;
  final m = months < 1 ? 1 : months;
  return Money((left + m - 1) ~/ m, target.currency);
}

/// Days looked back for the pace of the savings.
const int savingPaceDays = 90;

/// The month the savings of [accountIds] get to [target] keeping the pace of
/// the last [savingPaceDays], or of the days known when they are fewer: since
/// the first of [transactions], of any account. Null when they are not
/// growing, when it is further than ten years or with less than a month known.
DateTime? reachesTarget({
  required Money target,
  required Money saved,
  required Set<String> accountIds,
  required Iterable<Transaction> transactions,
  required DateTime today,
}) {
  final left = target.minorUnits - saved.minorUnits;
  if (left <= 0) return null;
  final since = _day(today).subtract(const Duration(days: savingPaceDays));
  var gained = 0;
  DateTime? first;
  for (final t in transactions) {
    if (t.status != TransactionStatus.confirmed ||
        t.occurredAt.isBefore(since) ||
        t.occurredAt.isAfter(today)) {
      continue;
    }
    if (first == null || t.occurredAt.isBefore(first)) first = t.occurredAt;
    if (t.amount.currency != target.currency) continue;
    for (final id in accountIds) {
      gained += t.effectOn(id).minorUnits;
    }
  }
  if (gained <= 0) return null;
  final known = daysBetween(first!, today);
  if (known < 30) return null;
  // Rounded up: it is reached some day of that month.
  final days = (left * known + gained - 1) ~/ gained;
  if (days > 3650) return null;
  final at = DateTime(today.year, today.month, today.day + days);
  return DateTime(at.year, at.month);
}

/// What kind of payment a [DueItem] is.
enum DueKind { loan, card, recurring }

/// A payment coming up: a loan installment, a credit card statement or a
/// recurring payment.
final class DueItem {
  const DueItem({
    required this.kind,
    required this.label,
    required this.due,
    required this.amount,
    this.accountId,
    this.income = false,
  });

  final DueKind kind;
  final String label;
  final DateTime due;

  /// What to pay (or receive, when [income]).
  final Money amount;

  /// The loan or card; for a recurring payment, the account it uses.
  final String? accountId;
  final bool income;

  int daysLeft(DateTime today) => due.difference(_day(today)).inDays;
}

/// What [due] adds up to before its next income, in [currency], and when that
/// is. Null without an income to wait for.
({Money total, DateTime until})? dueBeforeIncome(
  Iterable<DueItem> due,
  Currency currency,
) {
  final same = due.where((d) => d.amount.currency == currency);
  final until = same
      .where((d) => d.income)
      .map((d) => d.due)
      .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
  if (until == null) return null;
  return (
    total: same
        .where((d) => !d.income && d.due.isBefore(until))
        .fold(Money.zero(currency), (sum, d) => sum + d.amount),
    until: until,
  );
}

/// Payments due within [days] days of [today], soonest first.
/// [loans]: (account, due, installment) of each loan. Cards appear when
/// something is owed on them ([balances] negative); recurring payments
/// when active and not already created this month ([createdRefs]).
List<DueItem> dueSoon({
  required DateTime today,
  required Iterable<Account> accounts,
  required Map<String, Money> balances,
  required Iterable<(Account, DateTime, Money)> loans,
  required Iterable<RecurringLike> recurring,
  required Set<String> createdRefs,
  int days = 31,
}) {
  final t = _day(today);
  final limit = DateTime(t.year, t.month, t.day + days);
  final items =
      <DueItem>[
          for (final (a, due, amount) in loans)
            DueItem(
              kind: DueKind.loan,
              label: a.name,
              due: due,
              amount: amount,
              accountId: a.id,
            ),
          for (final a in accounts)
            if (cardCycle(a, t) case final c?)
              if ((balances[a.id]?.minorUnits ?? 0) < 0)
                DueItem(
                  kind: DueKind.card,
                  label: a.name,
                  due: c.due,
                  amount: Money(-balances[a.id]!.minorUnits, a.currency),
                  accountId: a.id,
                ),
          for (final r in recurring)
            if (r.active && !createdRefs.contains(r.refFor(r.nextDue(t))))
              DueItem(
                kind: DueKind.recurring,
                label: r.name,
                due: r.nextDue(t),
                amount: r.amount,
                accountId: r.accountId,
                income: r.isIncome,
              ),
        ].where((i) => i.due.isBefore(limit)).toList()
        ..sort((a, b) => a.due.compareTo(b.due));
  return items;
}

/// The parts of a recurring payment [dueSoon] needs.
abstract interface class RecurringLike {
  String get name;
  Money get amount;
  bool get active;
  bool get isIncome;
  String? get accountId;
  DateTime nextDue(DateTime today);
  String refFor(DateTime day);
}
