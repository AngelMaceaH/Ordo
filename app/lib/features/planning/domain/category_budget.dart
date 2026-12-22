import 'package:meta/meta.dart';
import 'package:ordo/features/planning/domain/planning.dart';

/// A category with what was spent in it and its monthly limit, in minor
/// units.
@immutable
final class CategoryBudget {
  const CategoryBudget({
    required this.category,
    required this.spent,
    required this.limit,
    required this.hasOwnLimit,
    this.parts = const [],
  });

  final Category category;

  /// Includes its subcategories.
  final int spent;

  /// Its own limit or, without one, the sum of its subcategories'.
  final int? limit;
  final bool hasOwnLimit;

  /// Its subcategories.
  final List<CategoryBudget> parts;

  /// The part of [spent] that some limit covers.
  int get covered => hasOwnLimit
      ? spent
      : parts.fold(0, (sum, p) => sum + (p.hasOwnLimit ? p.spent : 0));
}

/// The main categories with their subcategories inside: with a limit first,
/// then by what was spent.
List<CategoryBudget> categoryBudgets({
  required Iterable<Category> categories,
  required Map<String, int> limits,
  required Map<String?, int> spend,
}) {
  List<CategoryBudget> sorted(Iterable<CategoryBudget> rows) =>
      [...rows]..sort((a, b) {
        final byLimit = (b.limit == null ? 0 : 1) - (a.limit == null ? 0 : 1);
        return byLimit != 0 ? byLimit : b.spent.compareTo(a.spent);
      });
  CategoryBudget single(Category c) => CategoryBudget(
    category: c,
    spent: spend[c.id] ?? 0,
    limit: limits[c.id],
    hasOwnLimit: limits.containsKey(c.id),
  );
  return sorted([
    for (final c in categories.main)
      if (categories.partsOf(c) case final inside when inside.isNotEmpty)
        () {
          final parts = sorted(inside.map(single));
          final partLimits = [for (final p in parts) ?p.limit];
          return CategoryBudget(
            category: c,
            spent: parts.fold(spend[c.id] ?? 0, (sum, p) => sum + p.spent),
            limit:
                limits[c.id] ??
                (partLimits.isEmpty
                    ? null
                    : partLimits.fold<int>(0, (sum, l) => sum + l)),
            hasOwnLimit: limits.containsKey(c.id),
            parts: parts,
          );
        }()
      else
        single(c),
  ]);
}
