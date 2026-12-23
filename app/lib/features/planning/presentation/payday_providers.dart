import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/money_month.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/domain/budget_suggestion.dart';
import 'package:ordo/features/planning/domain/card_room.dart';
import 'package:ordo/features/planning/domain/month_close.dart';
import 'package:ordo/features/planning/domain/payday_plan.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// Days before the salary from which Inicio mentions it.
const int paydaySoonDays = 3;

/// The plan of the salary that just came or, some days later, of the next
/// one. Null while loading and without a salary to tell.
final paydayPlanProvider = Provider<PaydayPlan?>((ref) {
  final accounts = ref.watch(accountsProvider).value;
  final categories = ref.watch(categoriesProvider).value;
  final recurring = ref.watch(recurringProvider).value;
  final goals = ref.watch(goalsProvider).value;
  final recent = ref.watch(recentMovementsProvider).value;
  final thisMonth = ref.watch(thisMonthMovementsProvider).value;
  final lastMonth = ref.watch(lastMonthMovementsProvider).value;
  if (accounts == null ||
      categories == null ||
      recurring == null ||
      goals == null ||
      recent == null ||
      thisMonth == null ||
      lastMonth == null) {
    return null;
  }
  final months = ref.watch(moneyMonthsProvider);
  final month = months.current;
  final nextPayday = ref.watch(nextPaydayProvider);
  final came =
      month.paid && daysBetween(month.from, months.today) <= closeNoticeDays;
  final salaries = [
    for (final t in recent)
      if (isSalary(t) &&
          t.amount.currency == Currency.hnl &&
          month.contains(dayOf(t.occurredAt)))
        t,
  ];
  final int salary;
  if (came) {
    salary = salaries.fold(0, (sum, t) => sum + t.amount.minorUnits);
  } else {
    salary = ref.watch(fixedIncomeProvider);
    if (nextPayday == null) return null;
  }
  if (salary <= 0) return null;

  final except = {
    for (final c in categories)
      if (const {loansCategory, 'imprevistos'}.contains(c.name.toLowerCase()))
        c.id,
  };
  // The fixed payments are counted on their own.
  int offCard(List<Transaction> month) => offCardSpending(
    month.where((t) => !(t.externalRef?.startsWith('recurring:') ?? false)),
    accounts,
    except: except,
  );
  final last = offCard(lastMonth);
  final running = came ? 0 : offCard(thisMonth);

  final salaryAccount = came
      ? salaries.first.accountId
      : recurring
            .where((r) => r.active && r.isIncome && isSalaryName(r.name))
            .firstOrNull
            ?.accountId;
  final savings = [
    for (final a in accounts)
      if (a.kind == AccountKind.savings &&
          a.currency == Currency.hnl &&
          a.id != salaryAccount)
        a,
  ];
  final payday = came ? month.from : nextPayday!;
  return paydayPlan(
    payday: payday,
    next: came
        ? nextPayday ?? month.to
        : DateTime(payday.year, payday.month + 1, payday.day),
    salaryAt: came
        ? salaries
              .map((t) => t.occurredAt)
              .reduce((a, b) => a.isBefore(b) ? a : b)
        : null,
    salary: salary,
    accounts: accounts,
    balances: ref.watch(accountBalancesProvider),
    transactions: recent,
    recurring: recurring,
    offCard: running > last ? running : last,
    salaryAccount: salaryAccount,
    savings: _whereToSave(savings, goals),
  );
});

/// The account of a savings goal still to reach, or the first one.
Account? _whereToSave(List<Account> savings, List<SavingsGoal> goals) {
  for (final g in goals) {
    if (g.reachedAt != null) continue;
    for (final a in savings) {
      if (a.id == g.accountId) return a;
    }
  }
  return savings.firstOrNull;
}
