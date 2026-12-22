import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';

/// A spending category: a built-in default (no owner) or the user's own.
@immutable
final class Category {
  const Category({
    required this.id,
    required this.name,
    required this.icon,
    required this.isDefault,
    this.parentId,
  });

  factory Category.fromRow(Map<String, dynamic> r) => Category(
    id: r['id'] as String,
    name: r['name'] as String,
    icon: (r['icon'] as String?) ?? 'tag',
    isDefault: r['user_id'] == null,
    parentId: r['parent_id'] as String?,
  );

  final String id;
  final String name;

  /// Icon key, see `categoryIcon` in the presentation layer.
  final String icon;
  final bool isDefault;

  /// The main category this one is a subcategory of.
  final String? parentId;
}

/// Categories with what they are a part of.
extension CategoryTree on Iterable<Category> {
  /// Those that are not inside another one.
  List<Category> get main {
    final all = wholes;
    return [
      for (final c in this)
        if (all[c.id]!.id == c.id) c,
    ];
  }

  /// Each main category followed by its subcategories.
  List<Category> get nested => [
    for (final c in main) ...[c, ...partsOf(c)],
  ];

  /// Those a limit is suggested for: the subcategories, or the main category
  /// when it has none or already has its own limit in [limits].
  List<Category> budgetable(Map<String, int> limits) => [
    for (final c in main)
      if (partsOf(c) case final parts
          when parts.isNotEmpty && !limits.containsKey(c.id))
        ...parts
      else
        c,
  ];

  /// The parts of [whole], or none.
  List<Category> partsOf(Category whole) => [
    for (final c in this)
      if (c.parentId == whole.id) c,
  ];

  /// Each category id with the whole it counts in (itself when it is not a
  /// part, or its whole is gone).
  Map<String, Category> get wholes {
    final byId = {for (final c in this) c.id: c};
    return {for (final c in this) c.id: byId[c.parentId] ?? c};
  }
}

/// How much the user wants to spend at most in a category each month.
@immutable
final class Budget {
  const Budget({
    required this.id,
    required this.categoryId,
    required this.amount,
  });

  factory Budget.fromRow(Map<String, dynamic> r) => Budget(
    id: r['id'] as String,
    categoryId: r['category_id'] as String,
    amount: Money(
      (r['amount_minor'] as num).toInt(),
      Currency.fromCode(r['currency'] as String),
    ),
  );

  final String id;
  final String categoryId;
  final Money amount;
}

/// A payment that repeats every month on [dayOfMonth]; the server creates it
/// as a movement to confirm when the day comes.
@immutable
final class RecurringPayment implements RecurringLike {
  const RecurringPayment({
    required this.id,
    required this.name,
    required this.direction,
    required this.amount,
    required this.dayOfMonth,
    required this.active,
    this.accountId,
    this.categoryId,
  });

  factory RecurringPayment.fromRow(Map<String, dynamic> r) => RecurringPayment(
    id: r['id'] as String,
    name: r['name'] as String,
    direction: r['direction'] == 'income'
        ? TransactionDirection.income
        : TransactionDirection.expense,
    amount: Money(
      (r['amount_minor'] as num).toInt(),
      Currency.fromCode(r['currency'] as String),
    ),
    dayOfMonth: (r['day_of_month'] as num).toInt(),
    active: r['active'] as bool? ?? true,
    accountId: r['account_id'] as String?,
    categoryId: r['category_id'] as String?,
  );

  final String id;
  @override
  final String name;
  final TransactionDirection direction;
  @override
  final Money amount;
  final int dayOfMonth;
  @override
  final bool active;
  @override
  final String? accountId;
  final String? categoryId;

  @override
  bool get isIncome => direction == TransactionDirection.income;

  /// External ref of the movement created for the month of [day].
  @override
  String refFor(DateTime day) =>
      'recurring:$id:${day.year}-${day.month.toString().padLeft(2, '0')}';

  /// The date it falls on in the month of [month]: [dayOfMonth], or the
  /// last day of a shorter month.
  DateTime dueIn(DateTime month) {
    final last = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(
      month.year,
      month.month,
      dayOfMonth > last ? last : dayOfMonth,
    );
  }

  /// Next date on or after [today] it falls on.
  @override
  DateTime nextDue(DateTime today) {
    final day = DateTime(today.year, today.month, today.day);
    final thisMonth = dueIn(day);
    return thisMonth.isBefore(day)
        ? dueIn(DateTime(day.year, day.month + 1))
        : thisMonth;
  }
}

/// Money to put aside, in one account or across all savings accounts.
@immutable
final class SavingsGoal {
  const SavingsGoal({
    required this.id,
    required this.name,
    required this.icon,
    required this.target,
    this.accountId,
    this.targetDate,
    this.reachedAt,
  });

  factory SavingsGoal.fromRow(Map<String, dynamic> r) {
    final currency = Currency.fromCode(r['currency'] as String);
    final date = r['target_date'] as String?;
    final reached = r['reached_at'] as String?;
    return SavingsGoal(
      id: r['id'] as String,
      name: r['name'] as String,
      icon: (r['icon'] as String?) ?? 'savings',
      target: Money((r['target_minor'] as num).toInt(), currency),
      accountId: r['account_id'] as String?,
      targetDate: date == null ? null : DateTime.parse(date),
      reachedAt: reached == null ? null : DateTime.parse(reached),
    );
  }

  final String id;
  final String name;
  final String icon;
  final Money target;

  /// Null: the sum of all savings accounts in the target's currency.
  final String? accountId;
  final DateTime? targetDate;
  final DateTime? reachedAt;
}
