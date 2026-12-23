import 'package:drift/drift.dart';
import 'package:ordo/core/data/local/app_database.dart';
import 'package:ordo/core/data/local/row_mappers.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/finance/domain/repositories/account_repository.dart';
import 'package:ordo/features/finance/domain/repositories/transaction_repository.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';

/// Local-first transaction store. Every write marks the row dirty and calls
/// [onLocalChange] so the sync engine can push it.
final class LocalTransactionRepository implements TransactionRepository {
  LocalTransactionRepository(this._db, {required this.onLocalChange});

  final AppDatabase _db;
  final void Function() onLocalChange;

  $LocalTransactionsTable get _t => _db.localTransactions;

  @override
  Stream<List<Transaction>> watchRecent({int limit = 50}) {
    final query = _db.select(_t)
      ..where(
        (r) =>
            r.deletedAt.isNull() &
            r.status.equals(Wire.status(TransactionStatus.confirmed)),
      )
      ..orderBy([(r) => OrderingTerm.desc(r.occurredAt)])
      ..limit(limit);
    return query.watch().map(_toDomain);
  }

  @override
  Stream<List<DateTime>> watchActiveMonths() {
    final query = _db.selectOnly(_t)
      ..addColumns([_t.occurredAt])
      ..where(
        _t.deletedAt.isNull() &
            _t.status.equals(Wire.status(TransactionStatus.confirmed)),
      );
    return query.watch().map(
      (rows) => monthsWithData(rows.map((r) => r.read(_t.occurredAt)!)),
    );
  }

  @override
  Stream<List<Transaction>> watchPendingReview() {
    final query = _db.select(_t)
      ..where(
        (r) =>
            r.deletedAt.isNull() &
            r.status.equals(Wire.status(TransactionStatus.pendingReview)),
      )
      ..orderBy([(r) => OrderingTerm.desc(r.occurredAt)]);
    return query.watch().map(_toDomain);
  }

  @override
  Stream<List<Transaction>> watchRange({
    required DateTime from,
    required DateTime to,
  }) {
    final query = _db.select(_t)
      ..where(
        (r) =>
            r.deletedAt.isNull() &
            r.occurredAt.isBiggerOrEqualValue(from) &
            r.occurredAt.isSmallerThanValue(to),
      )
      ..orderBy([(r) => OrderingTerm.desc(r.occurredAt)]);
    return query.watch().map(_toDomain);
  }

  @override
  Future<void> save(Transaction tx) async {
    await _db
        .into(_t)
        .insertOnConflictUpdate(
          LocalTransactionsCompanion.insert(
            id: tx.id,
            userId: tx.userId,
            accountId: Value(tx.accountId),
            toAccountId: Value(tx.toAccountId),
            loan: Value(tx.loan?.name),
            counterparty: Value(tx.counterparty),
            installments: Value(tx.installments),
            loanDueOn: Value(_day(tx.loanDueOn)),
            categoryId: Value(tx.categoryId),
            direction: tx.direction.name,
            amountMinor: tx.amount.minorUnits,
            currency: tx.amount.currency.code,
            merchant: Value(tx.merchant),
            note: Value(tx.note),
            occurredAt: tx.occurredAt,
            source: tx.source.name,
            status: Wire.status(tx.status),
            externalRef: Value(tx.externalRef),
            // Saving an entity always (re)activates it; used by undo delete.
            deletedAt: const Value(null),
            dirty: const Value(true),
            localUpdatedAt: DateTime.now(),
            syncError: const Value(null),
          ),
        );
    onLocalChange();
  }

  @override
  Future<void> confirm(String transactionId) => _update(
    transactionId,
    LocalTransactionsCompanion(
      status: Value(Wire.status(TransactionStatus.confirmed)),
    ),
  );

  @override
  Future<void> delete(String transactionId) => _update(
    transactionId,
    LocalTransactionsCompanion(deletedAt: Value(DateTime.now())),
  );

  Future<void> _update(String id, LocalTransactionsCompanion changes) async {
    final count = await (_db.update(_t)..where((r) => r.id.equals(id))).write(
      changes.copyWith(
        dirty: const Value(true),
        localUpdatedAt: Value(DateTime.now()),
        syncError: const Value(null),
      ),
    );
    if (count == 0) {
      throw StateError('Transaction $id not found');
    }
    onLocalChange();
  }

  static List<Transaction> _toDomain(List<TransactionRow> rows) =>
      rows.map((r) => r.toDomain()).toList(growable: false);
}

final class LocalAccountRepository implements AccountRepository {
  LocalAccountRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<List<Account>> watchActive() {
    final query = _db.select(_db.localAccounts)
      ..where((r) => r.archivedAt.isNull())
      ..orderBy([(r) => OrderingTerm.asc(r.name)]);
    return query.watch().map(
      (rows) => rows.map((r) => r.toDomain()).toList(growable: false),
    );
  }
}

final class LocalUserStatsRepository implements UserStatsRepository {
  LocalUserStatsRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<UserStats> watch() => _db
      .select(_db.localUserStats)
      .watchSingleOrNull()
      .map(
        (row) => row == null
            ? UserStats.empty
            : UserStats(
                totalXp: row.totalXp,
                currentStreak: row.currentStreak,
                longestStreak: row.longestStreak,
                spentXp: row.spentXp,
                lastActivity: DateTime.tryParse(row.lastActivity ?? ''),
              ),
      );
}

/// A calendar day as "YYYY-MM-DD", the wire form of a Postgres `date`.
String? _day(DateTime? d) => d == null
    ? null
    : '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
