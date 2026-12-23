import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/account_portfolio.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/insights/domain/money_notice.dart';
import 'package:ordo/features/planning/domain/category_budget.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/reports/domain/report.dart';
import 'package:ordo/features/reports/domain/report_period.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every notice for today, also the hidden ones. Empty while loading.
final _allNoticesProvider = Provider<List<MoneyNotice>>((ref) {
  final all = ref.watch(allMovementsProvider).value;
  final monthTxs = ref.watch(thisMonthMovementsProvider).value;
  final recurring = ref.watch(recurringProvider).value;
  final categories = ref.watch(categoriesProvider).value;
  final accounts = ref.watch(accountsProvider).value;
  if (all == null ||
      monthTxs == null ||
      recurring == null ||
      categories == null ||
      accounts == null) {
    return const [];
  }
  final months = ref.watch(moneyMonthsProvider);
  final now = DateTime.now();
  final currency =
      ref.watch(profileProvider).value?.defaultCurrency ?? Currency.hnl;
  final report = buildReport(
    period: ReportPeriod.of(ReportSpan.month, months.today, calendar: months),
    now: months.today,
    currency: currency,
    transactions: all,
    accounts: accounts,
    categories: categories,
    recurring: recurring,
  );
  final since = addDays(months.today, -200);
  return moneyNotices(
    now: now,
    currency: currency,
    month: months.current,
    transactions: all.where((t) => !t.occurredAt.isBefore(since)),
    monthTxs: monthTxs,
    recurring: recurring,
    // Limits are always in lempiras.
    budgets: currency == Currency.hnl
        ? categoryBudgets(
            categories: categories,
            limits: ref.watch(budgetLimitsProvider),
            spend: spendByCategory(monthTxs, Currency.hnl),
          )
        : const [],
    due: ref.watch(dueSoonProvider),
    projected: report.projectedExpense,
    liquid: _liquid(accounts, ref.watch(accountBalancesProvider), currency),
  );
});

Money? _liquid(
  List<Account> accounts,
  Map<String, Money> balances,
  Currency currency,
) => accounts.isEmpty
    ? null
    : Money(portfolio(accounts, balances, currency).liquid, currency);

const _hiddenKey = 'ordo.notices.hidden';

/// The notices the user hid, by id. On this device.
final hiddenNoticesProvider = AsyncNotifierProvider<HiddenNotices, Set<String>>(
  HiddenNotices.new,
);

class HiddenNotices extends AsyncNotifier<Set<String>> {
  /// The oldest are forgotten: they are about months long gone.
  static const int _most = 60;

  @override
  Future<Set<String>> build() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return {...?prefs.getStringList(_hiddenKey)};
    } on Exception {
      return const {};
    }
  }

  Future<void> hide(String id) => _set({...?state.value, id});

  Future<void> show(String id) => _set({...?state.value}..remove(id));

  Future<void> _set(Set<String> ids) async {
    final kept = ids.skip(ids.length > _most ? ids.length - _most : 0).toSet();
    state = AsyncData(kept);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_hiddenKey, [...kept]);
    } on Exception {
      // Hidden until the app closes.
    }
  }
}

/// What to tell the user about their money now, the most pressing first.
final moneyNoticesProvider = Provider<List<MoneyNotice>>((ref) {
  final hidden = ref.watch(hiddenNoticesProvider).value;
  // Not before knowing what was hidden: it would show for an instant.
  if (hidden == null) return const [];
  return [
    for (final n in ref.watch(_allNoticesProvider))
      if (!hidden.contains(n.id)) n,
  ];
});
