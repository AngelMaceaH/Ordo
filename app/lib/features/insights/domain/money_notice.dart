import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/money_month.dart';
import 'package:ordo/features/finance/domain/movement_filter.dart';
import 'package:ordo/features/planning/domain/category_budget.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';

/// Something about the money worth a look now. [id] stays the same while it
/// is about the same thing, so that hiding it lasts.
@immutable
sealed class MoneyNotice {
  const MoneyNotice(this.id);

  final String id;
}

/// What is due before the next income is more than there is.
final class ShortBeforePayday extends MoneyNotice {
  const ShortBeforePayday(
    super.id, {
    required this.due,
    required this.missing,
    required this.until,
  });

  final Money due;
  final Money missing;

  /// Of the next income.
  final DateTime until;
}

/// Two movements that look like the same one, written down twice.
final class PossibleDuplicate extends MoneyNotice {
  const PossibleDuplicate(super.id, {required this.kept, required this.extra});

  final Transaction kept;
  final Transaction extra;
}

/// At this pace the month spends more than it earned.
final class OverIncomePace extends MoneyNotice {
  const OverIncomePace(super.id, {required this.projected, required this.over});

  final Money projected;
  final Money over;
}

/// A category that runs out of its limit well before the month ends.
final class BudgetRunningOut extends MoneyNotice {
  const BudgetRunningOut(
    super.id, {
    required this.category,
    required this.usedPct,
    required this.left,
    required this.daysLeft,
  });

  final String category;
  final int usedPct;
  final Money left;
  final int daysLeft;
}

/// Much more than what is usually paid at the same place.
final class UnusualSpend extends MoneyNotice {
  const UnusualSpend(super.id, {required this.movement, required this.usual});

  final Transaction movement;
  final Money usual;
}

/// A charge that comes every month and is not among the fixed payments.
final class UnlistedSubscription extends MoneyNotice {
  const UnlistedSubscription(
    super.id, {
    required this.last,
    required this.day,
  });

  /// The latest charge.
  final Transaction last;

  /// Of the month it usually comes.
  final int day;
}

/// The notices for [now], the most pressing first. [transactions] are the
/// movements of the last months, of any status; [monthTxs] the confirmed ones
/// of the running [month] with their installments spread. [projected] is the
/// spending the month ends with at this pace; null when it is too soon to
/// tell. [liquid] is the money at hand, null while unknown.
List<MoneyNotice> moneyNotices({
  required DateTime now,
  required Currency currency,
  required MoneyMonth month,
  required Iterable<Transaction> transactions,
  required Iterable<Transaction> monthTxs,
  required Iterable<RecurringPayment> recurring,
  required Iterable<CategoryBudget> budgets,
  required Iterable<DueItem> due,
  Money? projected,
  Money? liquid,
}) {
  final confirmed = [
    for (final t in transactions)
      if (t.status == TransactionStatus.confirmed && !t.occurredAt.isAfter(now))
        t,
  ]..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
  return [
    ?_shortBeforePayday(now, currency, due, liquid),
    ..._duplicates(confirmed, now),
    ?_overIncome(month, currency, monthTxs, projected),
    ..._budgets(now, currency, month, budgets),
    ..._unusual(confirmed, now, currency),
    ..._subscriptions(confirmed, now, recurring),
  ];
}

ShortBeforePayday? _shortBeforePayday(
  DateTime now,
  Currency currency,
  Iterable<DueItem> due,
  Money? liquid,
) {
  if (liquid == null) return null;
  final payday = due
      .where((d) => d.income && d.amount.currency == currency)
      .map((d) => d.due)
      .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
  if (payday == null) return null;
  final total = due
      .where(
        (d) =>
            !d.income &&
            d.amount.currency == currency &&
            d.due.isBefore(payday),
      )
      .fold(0, (sum, d) => sum + d.amount.minorUnits);
  final missing = total - liquid.minorUnits;
  if (total == 0 || missing <= 0) return null;
  return ShortBeforePayday(
    'short:${dayKey(payday)}',
    due: Money(total, currency),
    missing: Money(missing, currency),
    until: payday,
  );
}

/// How far back a movement still is news.
const int _recentDays = 7;

String _name(Transaction t) => foldForSearch(t.merchant?.trim() ?? '');

bool _isSpend(Transaction t) =>
    t.direction == TransactionDirection.expense && t.loan == null;

/// The same amount on the same day at the same place, when at least one of
/// them was captured: who writes two coffees by hand means two coffees. Two
/// charges the same source tells apart are two charges.
Iterable<PossibleDuplicate> _duplicates(
  List<Transaction> txs,
  DateTime now,
) sync* {
  final from = addDays(dayOf(now), -_recentDays);
  final seen = <(DateTime, TransactionDirection, Money), List<Transaction>>{};
  for (final t in txs) {
    final day = dayOf(t.occurredAt);
    if (day.isBefore(from) || t.isTransfer || t.loan != null) continue;
    final same = seen.putIfAbsent((day, t.direction, t.amount), () => []);
    final twin = same.where((o) => _sameMovement(o, t)).firstOrNull;
    if (twin == null) {
      same.add(t);
      continue;
    }
    final extra = _worth(t) < _worth(twin) ? t : twin;
    yield PossibleDuplicate(
      'twice:${([t.id, twin.id]..sort()).join('+')}',
      kept: identical(extra, t) ? twin : t,
      extra: extra,
    );
  }
}

/// Which of two copies stays: the one of a fixed payment, so that it doesn't
/// look unpaid, then the one the bank told about.
int _worth(Transaction t) => switch (t.source) {
  TransactionSource.scheduled => 2,
  TransactionSource.email || TransactionSource.notification => 1,
  TransactionSource.manual => 0,
};

bool _sameMovement(Transaction a, Transaction b) {
  if (a.source == b.source) return false;
  final known = a.accountId != null && b.accountId != null;
  if (known && a.accountId != b.accountId) return false;
  final (x, y) = (_name(a), _name(b));
  // Told by hand it is often without a name.
  return x.isEmpty || y.isEmpty || x.contains(y) || y.contains(x);
}

OverIncomePace? _overIncome(
  MoneyMonth month,
  Currency currency,
  Iterable<Transaction> monthTxs,
  Money? projected,
) {
  if (projected == null) return null;
  final income = monthTxs
      .where(
        (t) =>
            t.direction == TransactionDirection.income &&
            t.countsInTotals &&
            t.amount.currency == currency,
      )
      .fold(0, (sum, t) => sum + t.amount.minorUnits);
  final over = projected.minorUnits - income;
  // Without an income there is nothing to compare with; a little over is
  // within what a projection gets wrong.
  if (income <= 0 || over * 20 < income) return null;
  return OverIncomePace(
    'pace:${dayKey(month.month)}',
    projected: projected,
    over: Money(over, currency),
  );
}

/// Part of the limit used, over the part of the month gone, that calls for a
/// notice.
const int _aheadPct = 20;

Iterable<BudgetRunningOut> _budgets(
  DateTime now,
  Currency currency,
  MoneyMonth month,
  Iterable<CategoryBudget> budgets,
) sync* {
  final gone = daysBetween(month.from, now) + 1;
  final daysLeft = month.days - gone;
  if (daysLeft < 3 || month.days <= 0) return;
  for (final b in budgets) {
    final limit = b.limit ?? 0;
    // Over the limit is already told in the budgets.
    if (limit <= 0 || b.spent > limit) continue;
    final used = b.spent * 100 ~/ limit;
    if (used < 80 || used - gone * 100 ~/ month.days < _aheadPct) continue;
    yield BudgetRunningOut(
      'budget:${b.category.id}:${dayKey(month.month)}',
      category: b.category.name,
      usedPct: used,
      left: Money(limit - b.spent, currency),
      daysLeft: daysLeft,
    );
  }
}

/// Earlier purchases needed to know what is usual.
const int _minHistory = 4;

/// Smallest difference worth a notice.
int _notable(Currency c) => switch (c) {
  Currency.hnl => 50000,
  Currency.usd => 2000,
};

Iterable<UnusualSpend> _unusual(
  List<Transaction> txs,
  DateTime now,
  Currency currency,
) sync* {
  final from = addDays(dayOf(now), -_recentDays);
  final before = <String, List<int>>{};
  for (final t in txs) {
    final name = _name(t);
    if (!_isSpend(t) ||
        t.installments != null ||
        name.isEmpty ||
        t.amount.currency != currency) {
      continue;
    }
    final history = before.putIfAbsent(name, () => []);
    final minor = t.amount.minorUnits;
    if (history.length >= _minHistory && !t.occurredAt.isBefore(from)) {
      final usual = _median(history);
      if (minor >= usual * 3 && minor - usual >= _notable(currency)) {
        yield UnusualSpend(
          'unusual:${t.id}',
          movement: t,
          usual: Money(usual, currency),
        );
      }
    }
    history.add(minor);
  }
}

int _median(List<int> values) {
  final sorted = [...values]..sort();
  final half = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[half]
      : (sorted[half - 1] + sorted[half]) ~/ 2;
}

/// Months in a row a charge comes before it looks like a subscription.
const int _minMonths = 3;

Iterable<UnlistedSubscription> _subscriptions(
  List<Transaction> txs,
  DateTime now,
  Iterable<RecurringPayment> recurring,
) sync* {
  // A paused one was already looked at.
  final listed = [
    for (final r in recurring)
      if (!r.isIncome) foldForSearch(r.name.trim()),
  ];
  final byName = <String, List<Transaction>>{};
  for (final t in txs) {
    final name = _name(t);
    if (!_isSpend(t) || t.installments != null || name.isEmpty) continue;
    (byName[name] ??= []).add(t);
  }
  for (final MapEntry(key: name, value: charges) in byName.entries) {
    if (charges.length < _minMonths ||
        listed.any((l) => l.contains(name) || name.contains(l))) {
      continue;
    }
    final ref = charges.last.externalRef ?? '';
    if (ref.startsWith('recurring:') || ref.startsWith('loan:')) continue;
    if (_isMonthly(charges, now)) {
      final days = [
        for (final t in charges.reversed.take(_minMonths))
          t.occurredAt.toLocal().day,
      ];
      yield UnlistedSubscription(
        'subscription:$name',
        last: charges.last,
        day: _median(days),
      );
    }
  }
}

/// Whether the last [charges] came once a month, around the same day and for
/// around the same amount, and still do.
bool _isMonthly(List<Transaction> charges, DateTime now) {
  final last = charges.sublist(charges.length - _minMonths);
  if (daysBetween(dayOf(last.last.occurredAt), now) > 35) return false;
  for (var i = 1; i < last.length; i++) {
    final gap = daysBetween(
      dayOf(last[i - 1].occurredAt),
      dayOf(last[i].occurredAt),
    );
    if (gap < 26 || gap > 35) return false;
  }
  // Bought more often than that before: a habit, not a subscription.
  final first = dayOf(last.first.occurredAt);
  final earlier = charges.length > _minMonths
      ? charges[charges.length - _minMonths - 1]
      : null;
  if (earlier != null && daysBetween(dayOf(earlier.occurredAt), first) < 26) {
    return false;
  }
  final amounts = [for (final t in last) t.amount.minorUnits]..sort();
  return last.every((t) => t.amount.currency == last.first.amount.currency) &&
      (amounts.last - amounts.first) * 100 <= amounts.first * 15;
}
