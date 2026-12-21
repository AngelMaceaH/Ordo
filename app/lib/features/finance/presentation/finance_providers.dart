import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';

final pendingReviewProvider = StreamProvider<List<Transaction>>(
  (ref) => ref.watch(transactionRepositoryProvider).watchPendingReview(),
);

/// Months that have data, newest first. Drives the year/month filter.
final activeMonthsProvider = StreamProvider<List<DateTime>>(
  (ref) => ref.watch(transactionRepositoryProvider).watchActiveMonths(),
);

/// The month the user picked; `null` means "the latest month with data".
final selectedMonthProvider = NotifierProvider<SelectedMonth, DateTime?>(
  SelectedMonth.new,
);

final class SelectedMonth extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void select(DateTime month) => state = DateTime(month.year, month.month);
}

/// The month shown on the home page: the picked one if it still has data,
/// else the latest month with data, else the current month.
final shownMonthProvider = Provider<DateTime>((ref) {
  final months = ref.watch(activeMonthsProvider).value ?? const <DateTime>[];
  final picked = ref.watch(selectedMonthProvider);
  if (picked != null && months.contains(picked)) return picked;
  if (months.isNotEmpty) return months.first;
  final now = DateTime.now();
  return DateTime(now.year, now.month);
});

final _shownMonthTransactionsProvider = StreamProvider<List<Transaction>>((
  ref,
) {
  final range = monthRange(ref.watch(shownMonthProvider));
  return ref
      .watch(transactionRepositoryProvider)
      .watchRange(from: range.from, to: range.to);
});

/// Confirmed transactions of the shown month, in chronological order.
final monthTransactionsProvider = Provider<AsyncValue<List<Transaction>>>(
  (ref) => ref
      .watch(_shownMonthTransactionsProvider)
      .whenData(
        (txs) =>
            txs.where((t) => t.status == TransactionStatus.confirmed).toList()
              ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt)),
      ),
);

final monthSummaryProvider =
    Provider<AsyncValue<Map<Currency, CurrencyTotals>>>(
      (ref) => ref.watch(_shownMonthTransactionsProvider).whenData(summarize),
    );

final accountsProvider = StreamProvider<List<Account>>(
  (ref) => ref.watch(accountRepositoryProvider).watchActive(),
);

final userStatsProvider = StreamProvider<UserStats>(
  (ref) => ref.watch(userStatsRepositoryProvider).watch(),
);
