import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';

final recentTransactionsProvider = StreamProvider<List<Transaction>>(
  (ref) => ref.watch(transactionRepositoryProvider).watchRecent(),
);

final pendingReviewProvider = StreamProvider<List<Transaction>>(
  (ref) => ref.watch(transactionRepositoryProvider).watchPendingReview(),
);

final monthSummaryProvider = StreamProvider<Map<Currency, CurrencyTotals>>((
  ref,
) {
  final range = monthRange(DateTime.now());
  return ref
      .watch(transactionRepositoryProvider)
      .watchRange(from: range.from, to: range.to)
      .map(summarize);
});

final accountsProvider = StreamProvider<List<Account>>(
  (ref) => ref.watch(accountRepositoryProvider).watchActive(),
);

final userStatsProvider = StreamProvider<UserStats>(
  (ref) => ref.watch(userStatsRepositoryProvider).watch(),
);
