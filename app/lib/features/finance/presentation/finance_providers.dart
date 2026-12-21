import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/account_balances.dart';
import 'package:ordo/features/finance/domain/account_portfolio.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_insights.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/finance/domain/personal_loans.dart';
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
  final month = ref.watch(shownMonthProvider);
  return _watchMonth(ref, month);
});

/// Movements that count in [month], including the monthly shares of
/// earlier purchases in installments.
Stream<List<Transaction>> _watchMonth(Ref ref, DateTime month) {
  final range = monthRange(month);
  return ref
      .watch(transactionRepositoryProvider)
      .watchRange(
        from: DateTime(
          month.year,
          month.month - installmentLookbackMonths,
        ),
        to: range.to,
      )
      .map((txs) => spreadInstallments(txs, month));
}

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

final _previousMonthTransactionsProvider = StreamProvider<List<Transaction>>((
  ref,
) {
  final shown = ref.watch(shownMonthProvider);
  return _watchMonth(ref, DateTime(shown.year, shown.month - 1));
});

/// KPIs of the shown month in the user's main currency.
final monthInsightsProvider = Provider<MonthInsights?>((ref) {
  final txs = ref.watch(_shownMonthTransactionsProvider).value;
  if (txs == null) return null;
  final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
  return computeInsights(
    month: ref.watch(shownMonthProvider),
    now: DateTime.now(),
    currency: ref.watch(profileProvider).value?.defaultCurrency ?? Currency.hnl,
    transactions: txs,
    previous: ref.watch(_previousMonthTransactionsProvider).value ?? const [],
    accountNames: {for (final a in accounts) a.id: a.name},
  );
});

/// Loan installments coming up, soonest first.
final upcomingPaymentsProvider = Provider<List<UpcomingPayment>>(
  (ref) => upcomingPayments(
    ref.watch(accountsProvider).value ?? const <Account>[],
    DateTime.now(),
  ),
);

final _balanceTransactionsProvider = StreamProvider<List<Transaction>>((ref) {
  final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
  if (accounts.isEmpty) return Stream.value(const []);
  // Accounts without a stated balance count every movement.
  final from = accounts.any((a) => a.balanceAt == null)
      ? DateTime(1970)
      : accounts
            .map((a) => a.balanceAt!)
            .reduce((a, b) => a.isBefore(b) ? a : b);
  return ref
      .watch(transactionRepositoryProvider)
      .watchRange(from: from, to: DateTime(9999));
});

/// Current balance per account id.
final accountBalancesProvider = Provider<Map<String, Money>>(
  (ref) => computeBalances(
    ref.watch(accountsProvider).value ?? const <Account>[],
    ref.watch(_balanceTransactionsProvider).value ?? const [],
  ),
);

/// Movements of roughly the last three months, for the spending pace.
final _recentTransactionsProvider = StreamProvider<List<Transaction>>((ref) {
  final now = DateTime.now();
  return ref
      .watch(transactionRepositoryProvider)
      .watchRange(
        from: DateTime(now.year, now.month - 3, now.day),
        to: DateTime(9999),
      );
});

/// Average spent per month in the main currency; null with no expenses.
final monthlySpendProvider = Provider<Money?>(
  (ref) => monthlySpend(
    ref.watch(_recentTransactionsProvider).value ?? const [],
    ref.watch(profileProvider).value?.defaultCurrency ?? Currency.hnl,
    DateTime.now(),
  ),
);

/// Confirmed movements of today, newest first.
final todayTransactionsProvider = StreamProvider<List<Transaction>>((ref) {
  final now = DateTime.now();
  final start = DateTime(now.year, now.month, now.day);
  return ref
      .watch(transactionRepositoryProvider)
      .watchRange(from: start, to: DateTime(now.year, now.month, now.day + 1))
      .map(
        (txs) =>
            txs.where((t) => t.status == TransactionStatus.confirmed).toList()
              ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt)),
      );
});

/// Money the user has lent, per person, from every confirmed movement.
final personalLoansProvider = StreamProvider<List<PersonalLoan>>(
  (ref) => ref
      .watch(transactionRepositoryProvider)
      .watchRange(from: DateTime(1970), to: DateTime(9999))
      .map(personalLoans),
);
