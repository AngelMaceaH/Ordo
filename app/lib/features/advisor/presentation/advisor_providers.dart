import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/advisor/data/supabase_advice_service.dart';
import 'package:ordo/features/advisor/domain/advice.dart';
import 'package:ordo/features/advisor/domain/life_facts.dart';
import 'package:ordo/features/advisor/domain/purchase_check.dart';
import 'package:ordo/features/advisor/domain/question.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/account_portfolio.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/month_insights.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/fitness/presentation/training_providers.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/reports/domain/report.dart';
import 'package:ordo/features/reports/domain/report_period.dart';
import 'package:ordo/features/reports/presentation/report_providers.dart';
import 'package:ordo/features/rewards/presentation/reward_providers.dart';

/// The user's money: now, these months and ahead.
final moneyPictureProvider = Provider<AsyncValue<MoneyPicture>>((ref) {
  final sources = [
    ref.watch(accountsProvider),
    ref.watch(recentMovementsProvider),
    ref.watch(recurringProvider),
    ref.watch(goalsProvider),
    ref.watch(budgetsProvider),
    ref.watch(categoriesProvider),
    ref.watch(thisMonthMovementsProvider),
    ref.watch(reportMovementsProvider),
  ];
  for (final s in sources) {
    if (s.hasError) return AsyncError(s.error!, s.stackTrace!);
    if (!s.hasValue) return const AsyncLoading();
  }
  final currency =
      ref.watch(profileProvider).value?.defaultCurrency ?? Currency.hnl;
  final today = DateTime.now();
  final accounts = ref.watch(accountsProvider).requireValue;
  final balances = ref.watch(accountBalancesProvider);
  final recurring = ref
      .watch(recurringProvider)
      .requireValue
      .where((r) => r.active && r.amount.currency == currency);

  final savings = accounts
      .where((a) => a.kind == AccountKind.savings && a.currency == currency)
      .fold(0, (sum, a) => sum + (balances[a.id]?.minorUnits ?? 0));
  final goals = <GoalStatus>[];
  for (final g in ref.watch(goalsProvider).requireValue) {
    if (g.target.currency != currency || g.reachedAt != null) continue;
    final now = g.accountId == null
        ? savings
        : balances[g.accountId]?.minorUnits ?? 0;
    goals.add((
      goal: g,
      now: Money(now, currency),
      perMonth: monthlyToReach(
        g.target,
        Money(now, currency),
        g.targetDate,
        today,
      ),
    ));
  }
  final thisMonth = ReportPeriod.of(
    ReportSpan.month,
    today,
    calendar: ref.watch(moneyMonthsProvider),
  );
  Report report(ReportPeriod period) => buildReport(
    period: period,
    now: today,
    currency: currency,
    transactions: ref.watch(reportMovementsProvider).requireValue,
    accounts: accounts,
    categories: ref.watch(categoriesProvider).requireValue,
    recurring: ref.watch(recurringProvider).requireValue,
  );

  final names = {
    for (final c in ref.watch(categoriesProvider).requireValue) c.id: c.name,
  };
  final spent = spendByCategory(
    ref.watch(thisMonthMovementsProvider).requireValue,
    currency,
  );
  final outlook = moneyOutlook(
    today: today,
    currency: currency,
    accounts: accounts,
    balances: balances,
    dues: ref.watch(dueSoonProvider),
    monthly: dueSoon(
      today: today,
      // Cards don't repeat: each statement depends on what is spent.
      accounts: const [],
      balances: const {},
      loans: [
        for (final p in upcomingPayments(accounts, today))
          (p.account, p.due, p.amount),
      ],
      recurring: ref.watch(recurringProvider).requireValue,
      createdRefs: const {},
      days: 62,
    ),
    recentTxs: ref.watch(recentMovementsProvider).requireValue,
    monthlySpend: ref.watch(monthlySpendProvider),
    recurringExpenses: Money(
      recurring
          .where((r) => !r.isIncome)
          .fold(0, (sum, r) => sum + r.amount.minorUnits),
      currency,
    ),
    hasRecurringIncome: recurring.any((r) => r.isIncome),
    goalsPerMonth: Money(
      goals.fold(0, (sum, g) => sum + (g.perMonth?.minorUnits ?? 0)),
      currency,
    ),
    budgets: [
      for (final b in ref.watch(budgetsProvider).requireValue)
        if (b.amount.currency == currency)
          (
            category: names[b.categoryId] ?? 'Sin categoría',
            left: Money(
              b.amount.minorUnits - (spent[b.categoryId] ?? 0),
              currency,
            ),
          ),
    ],
  );
  return AsyncData(
    MoneyPicture(
      outlook: outlook,
      month: report(thisMonth),
      lastMonth: report(thisMonth.previous),
      portfolio: portfolio(accounts, balances, currency),
      goals: goals,
    ),
  );
});

/// What the chat knows of the other modules. What did not load is left out:
/// the rest can still be answered.
final lifeFactsProvider = Provider<List<String>>(
  (ref) => lifeFacts(
    habits: ref.watch(habitProgressProvider).value,
    stats: ref.watch(userStatsProvider).value,
    rewards: ref.watch(rewardsProvider).value,
    plan: ref.watch(trainingPlanProvider).value,
  ),
);

final adviceServiceProvider = Provider<AdviceService>(
  (ref) => SupabaseAdviceService(ref.watch(supabaseClientProvider)),
);

/// How the AI's explanation is going.
enum AdviceState { loading, ready, limit, unavailable }

/// A question and its answer.
@immutable
final class AdvisorTurn {
  const AdvisorTurn({
    required this.id,
    required this.question,
    required this.check,
    this.followUp = false,
    this.canCheck = true,
    this.state = AdviceState.loading,
    this.advice,
  });

  final int id;
  final String question;

  /// Null when it is not about a purchase, or its price is not clear.
  final PurchaseCheck? check;

  /// Without a price of its own: about the purchase before it.
  final bool followUp;

  /// Whether there is an account to tell if a purchase fits.
  final bool canCheck;
  final AdviceState state;

  /// The AI's words, once [AdviceState.ready].
  final String? advice;
}

/// The questions of this session, newest first. Forgotten on closing the app.
final advisorProvider = NotifierProvider<Advisor, List<AdvisorTurn>>(
  Advisor.new,
);

class Advisor extends Notifier<List<AdvisorTurn>> {
  /// Earlier questions the AI gets, to follow the conversation.
  static const _remembered = 3;
  int _nextId = 0;

  @override
  List<AdvisorTurn> build() {
    // Another user's questions must not stay on screen.
    ref.watch(profileProvider.select((p) => p.value?.id));
    return const [];
  }

  /// Starts a new conversation.
  void clear() => state = const [];

  /// A purchase is answered at once with Ordo's own numbers; the AI's words
  /// come after.
  Future<void> ask(String question, MoneyPicture picture) async {
    final outlook = picture.outlook;
    final read = readQuestion(question, outlook.today);
    final previous = state.where((t) => t.check != null).firstOrNull?.check;
    final canCheck = !outlook.gaps.contains(DataGap.noSpendableAccount);
    final check = read.general || !canCheck
        ? null
        : read.price != null
        ? checkPurchase(read.price!, outlook, on: read.on)
        : previous == null
        ? null
        : checkPurchase(
            previous.price,
            outlook,
            on: read.on ?? previous.on,
          );
    // Another date for the same purchase deserves its own verdict.
    final followUp = check != null && read.price == null && read.on == null;
    final id = _nextId++;
    AdvisorTurn turn(AdviceState state, [String? advice]) => AdvisorTurn(
      id: id,
      question: question,
      check: check,
      followUp: followUp,
      canCheck: canCheck,
      state: state,
      advice: advice,
    );
    final history = [
      for (final t in state.take(_remembered).toList().reversed)
        if (t.advice case final a?) (question: t.question, answer: a),
    ];
    state = [turn(AdviceState.loading), ...state];

    AdvisorTurn answered;
    try {
      answered = turn(
        AdviceState.ready,
        await ref
            .read(adviceServiceProvider)
            .explain(
              question: question,
              facts: [
                ...moneyFacts(picture, check: check, followUp: followUp),
                ...ref.read(lifeFactsProvider),
              ],
              history: history,
            ),
      );
    } on AdviceLimitReached {
      answered = turn(AdviceState.limit);
    } on Object catch (_) {
      // No connection or no AI: the verdict is already on screen.
      answered = turn(AdviceState.unavailable);
    }
    if (!ref.mounted) return;
    state = [for (final t in state) t.id == id ? answered : t];
  }
}
