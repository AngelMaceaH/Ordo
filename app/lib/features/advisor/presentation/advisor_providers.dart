import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/advisor/data/supabase_advice_service.dart';
import 'package:ordo/features/advisor/domain/advice.dart';
import 'package:ordo/features/advisor/domain/purchase_check.dart';
import 'package:ordo/features/advisor/domain/purchase_price.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// The user's money ahead, or null while the data loads.
final moneyOutlookProvider = Provider<AsyncValue<MoneyOutlook>>((ref) {
  final sources = [
    ref.watch(accountsProvider),
    ref.watch(recentMovementsProvider),
    ref.watch(recurringProvider),
    ref.watch(goalsProvider),
    ref.watch(budgetsProvider),
    ref.watch(categoriesProvider),
    ref.watch(thisMonthMovementsProvider),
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
  var goals = 0;
  for (final g in ref.watch(goalsProvider).requireValue) {
    if (g.target.currency != currency || g.reachedAt != null) continue;
    final now = g.accountId == null
        ? savings
        : balances[g.accountId]?.minorUnits ?? 0;
    goals +=
        monthlyToReach(
          g.target,
          Money(now, currency),
          g.targetDate,
          today,
        )?.minorUnits ??
        0;
  }

  final names = {
    for (final c in ref.watch(categoriesProvider).requireValue) c.id: c.name,
  };
  final spent = spendByCategory(
    ref.watch(thisMonthMovementsProvider).requireValue,
    currency,
  );
  return AsyncData(
    moneyOutlook(
      today: today,
      currency: currency,
      accounts: accounts,
      balances: balances,
      dues: ref.watch(dueSoonProvider),
      recentTxs: ref.watch(recentMovementsProvider).requireValue,
      monthlySpend: ref.watch(monthlySpendProvider),
      recurringExpenses: Money(
        recurring
            .where((r) => !r.isIncome)
            .fold(0, (sum, r) => sum + r.amount.minorUnits),
        currency,
      ),
      hasRecurringIncome: recurring.any((r) => r.isIncome),
      goalsPerMonth: Money(goals, currency),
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
    ),
  );
});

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
    this.state = AdviceState.loading,
    this.advice,
  });

  final int id;
  final String question;

  /// Null when there is no clear price to go by.
  final PurchaseCheck? check;

  /// Without a price of its own: about the purchase before it.
  final bool followUp;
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

  /// Answers at once with Ordo's own numbers; the explanation comes after.
  Future<void> ask(String question, MoneyOutlook outlook) async {
    final price = priceIn(question);
    final previous = state.where((t) => t.check != null).firstOrNull?.check;
    final check = price != null
        ? checkPurchase(price, outlook)
        : previous == null
        ? null
        : checkPurchase(previous.price, outlook);
    final id = _nextId++;
    AdvisorTurn turn(AdviceState state, [String? advice]) => AdvisorTurn(
      id: id,
      question: question,
      check: check,
      followUp: price == null,
      state: state,
      advice: advice,
    );
    if (check == null) {
      state = [turn(AdviceState.unavailable), ...state];
      return;
    }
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
              facts: purchaseFacts(check),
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
