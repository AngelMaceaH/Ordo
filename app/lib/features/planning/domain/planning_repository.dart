import 'package:ordo/features/planning/domain/month_close.dart';
import 'package:ordo/features/planning/domain/planning.dart';

/// Why a planning change was not saved.
enum PlanningFailureReason { invalid, network }

final class PlanningFailure implements Exception {
  const PlanningFailure(this.reason, [this.cause]);

  final PlanningFailureReason reason;
  final Object? cause;

  /// For the user, in Spanish.
  String get message => reason == PlanningFailureReason.invalid
      ? 'Revisa los datos e intenta de nuevo'
      : 'Sin conexión: no se pudo guardar';

  @override
  String toString() => 'PlanningFailure($reason, $cause)';
}

/// Categories, budgets, recurring payments and savings goals. Reads come
/// from the local mirror (offline too); writes go to the server and need a
/// connection. Rows use the server's column names.
abstract interface class PlanningRepository {
  Stream<List<Category>> watchCategories();
  Stream<List<Budget>> watchBudgets();
  Stream<List<RecurringPayment>> watchRecurring();
  Stream<List<SavingsGoal>> watchGoals();

  /// Months whose close was already shown, on any device. Recording works
  /// offline too.
  Stream<List<CloseRecord>> watchCloses();
  Future<void> recordClose(CloseRecord record);

  /// Inserts or updates by `id`. Throws [PlanningFailure].
  Future<void> save(String table, Map<String, Object?> row);

  /// Soft-deletes. Throws [PlanningFailure].
  Future<void> remove(String table, String id);

  /// Sets the budget of a category (replacing any previous one), or clears
  /// it when [amountMinor] is null. Throws [PlanningFailure].
  Future<void> setBudget(
    String categoryId,
    String currency,
    int? amountMinor,
  );

  /// Awards the XP of the goal's reached milestones; returns the share of
  /// the target held now (0-100). Throws [PlanningFailure].
  Future<int> claimGoal(String goalId);

  /// Awards a finished challenge if it was met; returns whether it was. A
  /// monthly [period] is day 1 of the month the user's month is named after.
  /// Throws [PlanningFailure].
  Future<bool> claimChallenge(String code, DateTime period);

  /// XP earned in [from, to), by kind. Throws [PlanningFailure].
  Future<Map<String, int>> xpEarned(DateTime from, DateTime to);
}
