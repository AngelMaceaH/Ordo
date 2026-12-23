import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

/// Local mirror of `public.transactions` plus sync bookkeeping.
/// Enum-like columns keep the server's vocabulary (e.g. `pending_review`).
@DataClassName('TransactionRow')
class LocalTransactions extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get accountId => text().nullable()();
  TextColumn get toAccountId => text().nullable()();
  TextColumn get loan => text().nullable()();
  TextColumn get counterparty => text().nullable()();
  IntColumn get installments => integer().nullable()();
  TextColumn get loanDueOn => text().nullable()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get direction => text()();
  IntColumn get amountMinor => integer()();
  TextColumn get currency => text()();
  TextColumn get merchant => text().nullable()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get occurredAt => dateTime()();
  TextColumn get source => text()();
  TextColumn get status => text()();
  TextColumn get externalRef => text().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  /// True while the row has local changes not yet accepted by the server.
  BoolColumn get dirty => boolean().withDefault(const Constant(false))();

  /// Bumped on every local write; guards against clearing [dirty] for an edit
  /// made while a push was in flight.
  DateTimeColumn get localUpdatedAt => dateTime()();

  /// Set when the server permanently rejected the row; it is not retried until
  /// edited again.
  TextColumn get syncError => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('AccountRow')
class LocalAccounts extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get name => text()();
  TextColumn get kind => text()();
  TextColumn get currency => text()();
  TextColumn get institution => text().nullable()();

  /// Comma-separated last-4 groups, e.g. "1234,5678".
  TextColumn get matchLast4 => text().withDefault(const Constant(''))();
  IntColumn get loanInstallmentMinor => integer().nullable()();
  IntColumn get paymentDay => integer().nullable()();
  IntColumn get statementDay => integer().nullable()();
  TextColumn get payFromAccountId => text().nullable()();
  IntColumn get balanceMinor => integer().nullable()();
  DateTimeColumn get balanceAt => dateTime().nullable()();
  DateTimeColumn get archivedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('UserStatsRow')
class LocalUserStats extends Table {
  TextColumn get userId => text()();
  IntColumn get totalXp => integer()();
  IntColumn get currentStreak => integer()();
  IntColumn get longestStreak => integer()();

  /// XP already exchanged for rewards.
  IntColumn get spentXp => integer().withDefault(const Constant(0))();

  /// The last day with XP, as "YYYY-MM-DD".
  TextColumn get lastActivity => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {userId};
}

/// Last server `updated_at` pulled per entity.
@DataClassName('SyncCursorRow')
class SyncCursors extends Table {
  TextColumn get entity => text()();
  TextColumn get cursor => text()();

  @override
  Set<Column<Object>> get primaryKey => {entity};
}

/// Server rows of small user-edited tables (categories, budgets, recurring
/// payments, savings goals), kept as JSON. They are edited online and only
/// pulled here, so the app can show them offline.
@DataClassName('DocRow')
class LocalDocs extends Table {
  /// Server table name, e.g. `budgets`.
  TextColumn get kind => text()();
  TextColumn get id => text()();

  /// The row as JSON, with the server's column names.
  TextColumn get data => text()();

  @override
  Set<Column<Object>> get primaryKey => {kind, id};
}

/// Rows of [LocalDocs] changed here and not yet accepted by the server.
@DataClassName('PendingDocRow')
class PendingDocs extends Table {
  TextColumn get kind => text()();
  TextColumn get id => text()();

  /// The row to upsert as JSON; with `deleted_at` it is a removal.
  TextColumn get data => text()();

  /// New on every edit; guards against dropping one made during a push.
  TextColumn get stamp => text()();

  /// Set when the server refused it; not sent again until edited.
  TextColumn get syncError => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {kind, id};
}

@DriftDatabase(
  tables: [
    LocalTransactions,
    LocalAccounts,
    LocalUserStats,
    SyncCursors,
    LocalDocs,
    PendingDocs,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// One database file per user, so data never mixes on a shared device.
  /// Stored in the app support directory (not the user's Documents folder).
  factory AppDatabase.forUser(String userId) => AppDatabase(
    driftDatabase(
      name: 'ordo_$userId',
      native: const DriftNativeOptions(
        databaseDirectory: getApplicationSupportDirectory,
      ),
    ),
  );

  @override
  int get schemaVersion => 10;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await m.createIndex(
        Index(
          'local_transactions_occurred_idx',
          'CREATE INDEX local_transactions_occurred_idx '
              'ON local_transactions (occurred_at DESC)',
        ),
      );
      await m.createIndex(
        Index(
          'local_transactions_dirty_idx',
          'CREATE INDEX local_transactions_dirty_idx '
              'ON local_transactions (dirty) WHERE dirty = 1',
        ),
      );
    },
    onUpgrade: (m, from, to) async {
      if (from < 3) {
        // Accounts are a pull-only server mirror: rebuild with the new
        // columns and pull them again from scratch.
        await m.deleteTable(localAccounts.actualTableName);
        await m.createTable(localAccounts);
        await (delete(
          syncCursors,
        )..where((c) => c.entity.equals('accounts'))).go();
      }
      if (from < 4) {
        await m.addColumn(localTransactions, localTransactions.toAccountId);
      }
      if (from < 5) {
        await m.addColumn(localTransactions, localTransactions.loan);
        await m.addColumn(localTransactions, localTransactions.counterparty);
      }
      if (from < 6) {
        await m.addColumn(localTransactions, localTransactions.installments);
      }
      if (from < 7) {
        await m.addColumn(localTransactions, localTransactions.loanDueOn);
      }
      if (from < 8) {
        await m.addColumn(localAccounts, localAccounts.statementDay);
        await m.createTable(localDocs);
      }
      if (from < 9) {
        await m.addColumn(localUserStats, localUserStats.spentXp);
        await m.createTable(pendingDocs);
      }
      if (from < 10) {
        await m.addColumn(localUserStats, localUserStats.lastActivity);
      }
    },
  );
}
