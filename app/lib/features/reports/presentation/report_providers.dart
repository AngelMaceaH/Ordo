import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/reports/domain/report.dart';
import 'package:ordo/features/reports/domain/report_period.dart';

/// The period the reports page shows; opens on the current year.
final reportPeriodProvider =
    NotifierProvider<ReportPeriodNotifier, ReportPeriod>(
      ReportPeriodNotifier.new,
    );

final class ReportPeriodNotifier extends Notifier<ReportPeriod> {
  @override
  ReportPeriod build() => ReportPeriod.of(ReportSpan.year, DateTime.now());

  /// Changes the span around today, or around the start of a past period.
  void span(ReportSpan s) {
    final now = DateTime.now();
    state = ReportPeriod.of(s, state.contains(now) ? now : state.from);
  }

  void older() => state = state.previous;

  void newer() => state = state.next;

  void month(DateTime m) => state = ReportPeriod.of(ReportSpan.month, m);
}

/// Every movement: the report needs to know since when there are records.
final reportMovementsProvider = StreamProvider<List<Transaction>>(
  (ref) => ref
      .watch(transactionRepositoryProvider)
      .watchRange(from: DateTime(1970), to: DateTime(9999)),
);

final reportProvider = Provider<AsyncValue<Report>>((ref) {
  // Only the day matters: the clock ticks more often than that.
  final today = ref.watch(
    clockProvider.select((c) => dayOf(c.value ?? DateTime.now())),
  );
  final period = ref.watch(reportPeriodProvider);
  final currency =
      ref.watch(profileProvider).value?.defaultCurrency ?? Currency.hnl;
  final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
  final categories = ref.watch(categoriesProvider).value ?? const [];
  final recurring = ref.watch(recurringProvider).value ?? const [];
  return ref
      .watch(reportMovementsProvider)
      .whenData(
        (txs) => buildReport(
          period: period,
          now: today,
          currency: currency,
          transactions: txs,
          accounts: accounts,
          categories: categories,
          recurring: recurring,
        ),
      );
});
