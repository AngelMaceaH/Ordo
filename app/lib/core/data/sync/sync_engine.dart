import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:ordo/core/data/local/app_database.dart';
import 'package:ordo/core/data/sync/sync_remote.dart';

enum SyncPhase {
  idle,
  syncing,
  failed,

  /// All that the server knows how to keep is there; the rest waits here.
  partial,
}

/// Two-way sync between the local DB and Supabase.
///
/// * Push: dirty rows are upserted by id. Ids are client-generated UUIDs, so a
///   retried push is idempotent.
/// * Pull: rows with `updated_at` newer than the stored cursor. A local row
///   with unpushed changes is never overwritten (local edit wins and is
///   pushed next).
/// * XP and streaks are server-computed and only pulled.
final class SyncEngine {
  SyncEngine(this._db, this._remote, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final SyncRemote _remote;
  final DateTime Function() _clock;

  /// Max rows per upsert. Each upsert is one server transaction, so at most
  /// this many rows share an `updated_at`; it must stay below [pullPageSize].
  static const int pushBatchSize = 100;
  static const int pullPageSize = 500;

  /// Re-reads a short window before the cursor on each pull: a transaction
  /// that started earlier may commit after a later one was already pulled.
  static const Duration pullOverlap = Duration(minutes: 2);

  static const String _txCursor = 'transactions';
  static const String _accountCursor = 'accounts';

  /// Tables mirrored into `local_docs`.
  static const List<String> docTables = [
    'categories',
    'budgets',
    'recurring_payments',
    'savings_goals',
    monthCloses,
    ...editableDocs,
    'reward_redemptions',
  ];

  /// Those also edited offline through `pending_docs`, each after the ones
  /// it refers to.
  static const List<String> editableDocs = [
    'habits',
    'habit_logs',
    'weight_logs',
    'fitness_settings',
    'daily_checkins',
    'training_plans',
    'rewards',
    'life_goals',
    'life_goal_steps',
  ];

  static const Map<String, String> _parents = {
    'habit_logs': 'habits',
    'training_plans': 'habits',
    'life_goal_steps': 'life_goals',
  };

  /// Closes made here wait in `local_docs` with their month (`2026-12-01`)
  /// as id, and get the server's id once pushed.
  static const String monthCloses = 'month_closes';

  final StreamController<SyncPhase> _phase =
      StreamController<SyncPhase>.broadcast();
  SyncPhase _current = SyncPhase.idle;
  Future<void>? _running;
  bool _retried = false;
  bool _rerun = false;

  SyncPhase get phase => _current;
  Stream<SyncPhase> get phases => _phase.stream;

  /// Runs a sync, or schedules one more right after the sync in flight.
  /// Never throws: failures are reported through [phases].
  Future<void> sync() {
    if (_running != null) {
      _rerun = true;
      return _running!;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> dispose() => _phase.close();

  Future<void> _loop() async {
    do {
      _rerun = false;
      _emit(SyncPhase.syncing);
      try {
        await _retryRejected();
        // What the server does not have yet stops only its own step.
        var complete = true;
        for (final step in [
          _push,
          _pushCloses,
          _pushDocs,
          _pullTransactions,
          _pullAccounts,
          for (final table in docTables) () => _pullDocs(table),
          _pullStats,
        ]) {
          try {
            await step();
          } on SyncUnsupported {
            complete = false;
          }
        }
        _emit(complete ? SyncPhase.idle : SyncPhase.partial);
      } on Object {
        // Offline or server unavailable: keep local data, retry later.
        _emit(SyncPhase.failed);
        return;
      }
    } while (_rerun);
  }

  void _emit(SyncPhase p) {
    _current = p;
    if (!_phase.isClosed) _phase.add(p);
  }

  // ---------------------------------------------------------------------------
  // Push
  // ---------------------------------------------------------------------------

  /// Gives what the server rejected another chance each time the app opens:
  /// what was wrong may have been fixed on its side.
  Future<void> _retryRejected() async {
    if (_retried) return;
    await (_db.update(_db.localTransactions)
          ..where((r) => r.syncError.isNotNull()))
        .write(const LocalTransactionsCompanion(syncError: Value(null)));
    await (_db.update(_db.pendingDocs)..where((r) => r.syncError.isNotNull()))
        .write(const PendingDocsCompanion(syncError: Value(null)));
    _retried = true;
  }

  Future<void> _push() async {
    final t = _db.localTransactions;
    while (true) {
      final batch =
          await (_db.select(t)
                ..where((r) => r.dirty & r.syncError.isNull())
                ..orderBy([(r) => OrderingTerm.asc(r.localUpdatedAt)])
                ..limit(pushBatchSize))
              .get();
      if (batch.isEmpty) return;

      try {
        await _remote.upsertTransactions(batch.map(_toWire).toList());
        await _markPushed(batch);
      } on SyncRejected {
        // Find the offending rows one by one so they do not block the rest.
        for (final row in batch) {
          try {
            await _remote.upsertTransactions([_toWire(row)]);
            await _markPushed([row]);
          } on SyncRejected catch (e) {
            await (_db.update(t)..where((r) => r.id.equals(row.id))).write(
              LocalTransactionsCompanion(syncError: Value(e.message)),
            );
          }
        }
      }
    }
  }

  Future<void> _pushDocs() async {
    final p = _db.pendingDocs;
    final missing = <String>{};
    SyncUnsupported? unsupported;
    for (final table in editableDocs) {
      // Without their habit the server would reject them for good.
      if (missing.contains(_parents[table])) continue;
      try {
        await _pushDocsOf(p, table);
      } on SyncUnsupported catch (e) {
        missing.add(table);
        unsupported = e;
      }
    }
    if (unsupported != null) throw unsupported;
  }

  Future<void> _pushDocsOf($PendingDocsTable p, String table) async {
    final rows = await (_db.select(
      p,
    )..where((r) => r.kind.equals(table) & r.syncError.isNull())).get();
    for (var i = 0; i < rows.length; i += pushBatchSize) {
      final batch = rows.skip(i).take(pushBatchSize).toList();
      try {
        await _pushDocBatch(table, batch);
      } on SyncRejected {
        for (final row in batch) {
          try {
            await _pushDocBatch(table, [row]);
          } on SyncRejected catch (e) {
            await (_db.update(p)..where((r) => _sameEdit(r, row))).write(
              PendingDocsCompanion(syncError: Value(e.message)),
            );
          }
        }
      }
    }
  }

  Future<void> _pushDocBatch(String table, List<PendingDocRow> batch) async {
    await _remote.upsertRows(table, [
      for (final row in batch) jsonDecode(row.data) as Map<String, dynamic>,
    ]);
    await _db.transaction(() async {
      for (final row in batch) {
        await (_db.delete(
          _db.pendingDocs,
        )..where((r) => _sameEdit(r, row))).go();
      }
    });
  }

  static Expression<bool> _sameEdit($PendingDocsTable r, PendingDocRow row) =>
      r.kind.equals(row.kind) & r.id.equals(row.id) & r.stamp.equals(row.stamp);

  Future<void> _pushCloses() async {
    final d = _db.localDocs;
    final waiting =
        await (_db.select(d)..where(
              (r) => r.kind.equals(monthCloses) & r.id.length.equals(10),
            ))
            .get();
    for (final doc in waiting) {
      final data = jsonDecode(doc.data) as Map<String, dynamic>;
      final Map<String, dynamic> row;
      try {
        row = await _remote.recordMonthClose(
          month: doc.id,
          closedOn: (data['closed_on'] as String).substring(0, 10),
          limits: data['limits'] as Map<String, dynamic>,
        );
      } on SyncRejected {
        // It still counts on this device.
        continue;
      }
      await _db.transaction(() async {
        await (_db.delete(d)..where(
              (r) =>
                  r.kind.equals(monthCloses) &
                  r.id.equals(doc.id) &
                  r.data.equals(doc.data),
            ))
            .go();
        await _db
            .into(d)
            .insert(
              LocalDocsCompanion.insert(
                kind: monthCloses,
                id: row['id'] as String,
                data: jsonEncode(row),
              ),
              mode: InsertMode.insertOrReplace,
            );
      });
    }
  }

  /// Clears `dirty` only if the row was not edited again during the push.
  Future<void> _markPushed(List<TransactionRow> rows) => _db.transaction(
    () async {
      for (final row in rows) {
        await (_db.update(_db.localTransactions)..where(
              (r) =>
                  r.id.equals(row.id) &
                  r.localUpdatedAt.equals(row.localUpdatedAt),
            ))
            .write(const LocalTransactionsCompanion(dirty: Value(false)));
      }
    },
  );

  static Map<String, Object?> _toWire(TransactionRow r) => {
    'id': r.id,
    'user_id': r.userId,
    'account_id': r.accountId,
    'to_account_id': r.toAccountId,
    'loan': r.loan,
    'counterparty': r.counterparty,
    'installments': r.installments,
    'loan_due_on': r.loanDueOn,
    'category_id': r.categoryId,
    'direction': r.direction,
    'amount_minor': r.amountMinor,
    'currency': r.currency,
    'merchant': r.merchant,
    'note': r.note,
    'occurred_at': r.occurredAt.toUtc().toIso8601String(),
    'source': r.source,
    'status': r.status,
    'external_ref': r.externalRef,
    'deleted_at': r.deletedAt?.toUtc().toIso8601String(),
  };

  // ---------------------------------------------------------------------------
  // Pull
  // ---------------------------------------------------------------------------

  Future<void> _pullTransactions() => _pullPaged(
    cursorKey: _txCursor,
    fetch: (since) =>
        _remote.transactionsChangedSince(since, limit: pullPageSize),
    apply: (rows) async {
      final t = _db.localTransactions;
      final ids = rows.map((r) => r['id'] as String).toList();
      final dirtyIds =
          (await (_db.selectOnly(t)
                    ..addColumns([t.id])
                    ..where(t.id.isIn(ids) & t.dirty))
                  .get())
              .map((r) => r.read(t.id)!)
              .toSet();
      await _db.batch((b) {
        for (final row in rows) {
          if (dirtyIds.contains(row['id'])) continue;
          b.insert(t, _txFromWire(row), mode: InsertMode.insertOrReplace);
        }
      });
    },
  );

  Future<void> _pullAccounts() => _pullPaged(
    cursorKey: _accountCursor,
    fetch: (since) => _remote.accountsChangedSince(since, limit: pullPageSize),
    apply: (rows) => _db.batch((b) {
      for (final row in rows) {
        b.insert(
          _db.localAccounts,
          LocalAccountsCompanion.insert(
            id: row['id'] as String,
            userId: row['user_id'] as String,
            name: row['name'] as String,
            kind: row['kind'] as String,
            currency: row['currency'] as String,
            institution: Value(row['institution'] as String?),
            matchLast4: Value(
              ((row['match_last4'] as List<dynamic>?) ?? const [])
                  .cast<String>()
                  .join(','),
            ),
            loanInstallmentMinor: Value(
              (row['loan_installment_minor'] as num?)?.toInt(),
            ),
            paymentDay: Value((row['payment_day'] as num?)?.toInt()),
            statementDay: Value((row['statement_day'] as num?)?.toInt()),
            payFromAccountId: Value(row['pay_from_account_id'] as String?),
            balanceMinor: Value((row['balance_minor'] as num?)?.toInt()),
            balanceAt: Value(_parseTs(row['balance_at'])),
            archivedAt: Value(_parseTs(row['archived_at'])),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
    }),
  );

  /// Soft-deleted rows (`deleted_at` set) are removed locally. Those edited
  /// here since are left alone.
  Future<void> _pullDocs(String table) => _pullPaged(
    cursorKey: 'doc:$table',
    fetch: (since) =>
        _remote.rowsChangedSince(table, since, limit: pullPageSize),
    apply: (rows) => _db.transaction(() async {
      final edited = {
        for (final r in await (_db.select(
          _db.pendingDocs,
        )..where((r) => r.kind.equals(table))).get())
          r.id,
      };
      await _db.batch((b) => _applyDocs(b, table, rows, edited));
    }),
  );

  void _applyDocs(
    Batch b,
    String table,
    List<Map<String, dynamic>> rows,
    Set<String> edited,
  ) {
    for (final row in rows) {
      final id = row['id'] as String;
      if (edited.contains(id)) continue;
      if (row['deleted_at'] != null) {
        b.deleteWhere(
          _db.localDocs,
          (d) => d.kind.equals(table) & d.id.equals(id),
        );
      } else {
        b.insert(
          _db.localDocs,
          LocalDocsCompanion.insert(
            kind: table,
            id: id,
            data: jsonEncode(row),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
    }
  }

  Future<void> _pullStats() async {
    final row = await _remote.userStats();
    if (row == null) return;
    await _db
        .into(_db.localUserStats)
        .insertOnConflictUpdate(
          LocalUserStatsCompanion.insert(
            userId: row['user_id'] as String,
            totalXp: (row['total_xp'] as num).toInt(),
            currentStreak: (row['current_streak'] as num).toInt(),
            longestStreak: (row['longest_streak'] as num).toInt(),
            spentXp: Value((row['spent_xp'] as num?)?.toInt() ?? 0),
            lastActivity: Value(row['last_activity_date'] as String?),
          ),
        );
  }

  Future<void> _pullPaged({
    required String cursorKey,
    required Future<List<Map<String, dynamic>>> Function(String? since) fetch,
    required Future<void> Function(List<Map<String, dynamic>> rows) apply,
  }) async {
    final stored = await _readCursor(cursorKey);
    var since = stored == null
        ? null
        : DateTime.parse(
            stored,
          ).subtract(pullOverlap).toUtc().toIso8601String();

    while (true) {
      var page = await fetch(since);
      if (page.isEmpty) return;

      final full = page.length >= pullPageSize;
      if (full) {
        // Rows sharing the last timestamp may continue on the next page;
        // drop them here and re-read them from the previous timestamp.
        final lastTs = page.last['updated_at'];
        final trimmed = page.where((r) => r['updated_at'] != lastTs).toList();
        if (trimmed.isNotEmpty) page = trimmed;
      }

      await apply(page);
      final newest = page.last['updated_at'] as String;
      await _writeCursor(cursorKey, newest, previous: stored);
      if (!full) return;
      since = newest;
    }
  }

  Future<String?> _readCursor(String key) async {
    final row = await (_db.select(
      _db.syncCursors,
    )..where((r) => r.entity.equals(key))).getSingleOrNull();
    return row?.cursor;
  }

  /// Never moves a cursor backwards (the overlap window re-reads older rows).
  Future<void> _writeCursor(
    String key,
    String value, {
    required String? previous,
  }) async {
    if (previous != null &&
        DateTime.parse(value).isBefore(DateTime.parse(previous))) {
      return;
    }
    await _db
        .into(_db.syncCursors)
        .insertOnConflictUpdate(
          SyncCursorsCompanion.insert(entity: key, cursor: value),
        );
  }

  LocalTransactionsCompanion _txFromWire(Map<String, dynamic> r) =>
      LocalTransactionsCompanion.insert(
        id: r['id'] as String,
        userId: r['user_id'] as String,
        accountId: Value(r['account_id'] as String?),
        toAccountId: Value(r['to_account_id'] as String?),
        loan: Value(r['loan'] as String?),
        counterparty: Value(r['counterparty'] as String?),
        installments: Value((r['installments'] as num?)?.toInt()),
        loanDueOn: Value(r['loan_due_on'] as String?),
        categoryId: Value(r['category_id'] as String?),
        direction: r['direction'] as String,
        amountMinor: (r['amount_minor'] as num).toInt(),
        currency: r['currency'] as String,
        merchant: Value(r['merchant'] as String?),
        note: Value(r['note'] as String?),
        occurredAt: DateTime.parse(r['occurred_at'] as String),
        source: r['source'] as String,
        status: r['status'] as String,
        externalRef: Value(r['external_ref'] as String?),
        deletedAt: Value(_parseTs(r['deleted_at'])),
        dirty: const Value(false),
        localUpdatedAt: _clock(),
      );

  static DateTime? _parseTs(Object? v) =>
      v == null ? null : DateTime.parse(v as String);
}
