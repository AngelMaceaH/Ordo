import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/movement_filter.dart';

/// An expense made often, to write it down again in one tap.
final class FrequentExpense {
  const FrequentExpense({
    required this.last,
    required this.times,
    required this.usual,
  });

  /// The latest one: its name, account and category are the likely ones.
  final Transaction last;
  final int times;

  /// What it costs when it mostly costs the same; null when it varies.
  final Money? usual;
}

/// Days looked back for what is frequent.
const int frequentDays = 90;

/// Times something is bought in [frequentDays] to be frequent.
const int _minTimes = 3;

/// What was bought most often in the last [frequentDays], most frequent
/// first. Fixed payments and installments are written down elsewhere.
List<FrequentExpense> frequentExpenses(
  Iterable<Transaction> transactions,
  DateTime now, {
  int most = 6,
}) {
  final since = addDays(dayOf(now), -frequentDays);
  final byName = <String, List<Transaction>>{};
  for (final t in transactions) {
    final name = foldForSearch(t.merchant?.trim() ?? '');
    final ref = t.externalRef ?? '';
    if (name.isEmpty ||
        t.direction != TransactionDirection.expense ||
        t.status != TransactionStatus.confirmed ||
        t.loan != null ||
        t.installments != null ||
        ref.startsWith('recurring:') ||
        ref.startsWith('loan:') ||
        t.occurredAt.isBefore(since) ||
        t.occurredAt.isAfter(now)) {
      continue;
    }
    (byName[name] ??= []).add(t);
  }
  final out =
      [
        for (final same in byName.values)
          if (same.length >= _minTimes)
            FrequentExpense(
              last: same.reduce(
                (a, b) => b.occurredAt.isAfter(a.occurredAt) ? b : a,
              ),
              times: same.length,
              usual: _usual(same),
            ),
      ]..sort((a, b) {
        final c = b.times.compareTo(a.times);
        return c != 0 ? c : b.last.occurredAt.compareTo(a.last.occurredAt);
      });
  return out.take(most).toList();
}

/// The amount of at least half of [same].
Money? _usual(List<Transaction> same) {
  final counts = <Money, int>{};
  for (final t in same) {
    counts[t.amount] = (counts[t.amount] ?? 0) + 1;
  }
  final top = counts.entries.reduce((a, b) => b.value > a.value ? b : a);
  return top.value * 2 >= same.length ? top.key : null;
}
