/// Server side of the sync protocol. Rows use the Postgres column names.
abstract interface class SyncRemote {
  /// Upserts by `id`. Throws [SyncRejected] when the server refuses the data
  /// itself (constraint / validation), [SyncUnsupported] when it lacks what
  /// is asked for (reads too), or any other exception for transient
  /// failures (network, auth) that should be retried later.
  Future<void> upsertTransactions(List<Map<String, Object?>> rows);

  /// The same for the rows of any other [table].
  Future<void> upsertRows(String table, List<Map<String, dynamic>> rows);

  /// Records the close of a month and returns the row that stays, which may
  /// be another device's. Throws like [upsertTransactions].
  Future<Map<String, dynamic>> recordMonthClose({
    required String month,
    required String closedOn,
    required Map<String, dynamic> limits,
  });

  /// Rows with `updated_at > since` (all rows when null), oldest first.
  Future<List<Map<String, dynamic>>> transactionsChangedSince(
    String? since, {
    required int limit,
  });

  Future<List<Map<String, dynamic>>> accountsChangedSince(
    String? since, {
    required int limit,
  });

  /// All columns of [table]'s rows with `updated_at > since`, oldest first.
  Future<List<Map<String, dynamic>>> rowsChangedSince(
    String table,
    String? since, {
    required int limit,
  });

  /// The signed-in user's `user_stats` row, if any.
  Future<Map<String, dynamic>?> userStats();
}

/// The server answered that it does not have the table, column or function
/// asked for, as when this version of the app is newer than its database.
/// The rest can still sync.
final class SyncUnsupported implements Exception {
  const SyncUnsupported(this.message);

  final String message;

  @override
  String toString() => 'SyncUnsupported($message)';
}

/// The server permanently rejected the payload; retrying will not help.
final class SyncRejected implements Exception {
  const SyncRejected(this.message);

  final String message;

  @override
  String toString() => 'SyncRejected($message)';
}
