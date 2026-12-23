import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:ordo/core/data/local/app_database.dart';
import 'package:ordo/core/util/uuid.dart';

/// Rows of the tables edited offline (`SyncEngine.editableDocs`): a change
/// shows at once and waits in `pending_docs` for the server.
final class DocStore {
  DocStore(this._db, {required this.onLocalChange});

  final AppDatabase _db;

  /// Asks for a sync soon.
  final void Function() onLocalChange;

  Stream<List<T>> watch<T>(
    String kind,
    T Function(Map<String, dynamic> row) parse,
  ) => (_db.select(_db.localDocs)..where((d) => d.kind.equals(kind)))
      .watch()
      .map(
        (rows) => [
          for (final r in rows)
            parse(jsonDecode(r.data) as Map<String, dynamic>),
        ],
      );

  /// Inserts or replaces the [row] with its `id`, in server format.
  Future<void> put(String kind, Map<String, Object?> row) => _write(kind, {
    ...row,
    'deleted_at': null,
  });

  /// Soft-deletes it. [row] is whole, since the server may not have it yet.
  Future<void> remove(String kind, Map<String, Object?> row) => _write(kind, {
    ...row,
    'deleted_at': DateTime.now().toUtc().toIso8601String(),
  });

  Future<void> _write(String kind, Map<String, Object?> row) async {
    final id = row['id']! as String;
    final data = jsonEncode(row);
    await _db.transaction(() async {
      if (row['deleted_at'] == null) {
        await _db
            .into(_db.localDocs)
            .insertOnConflictUpdate(
              LocalDocsCompanion.insert(kind: kind, id: id, data: data),
            );
      } else {
        await (_db.delete(
          _db.localDocs,
        )..where((d) => d.kind.equals(kind) & d.id.equals(id))).go();
      }
      await _db
          .into(_db.pendingDocs)
          .insert(
            PendingDocsCompanion.insert(
              kind: kind,
              id: id,
              data: data,
              stamp: uuidV4(),
            ),
            mode: InsertMode.insertOrReplace,
          );
    });
    onLocalChange();
  }
}
