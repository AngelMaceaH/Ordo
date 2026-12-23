import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/data/local/app_database.dart';
import 'package:ordo/core/data/local/local_repositories.dart';

void main() {
  test('a phone with the version before keeps its data', () async {
    final folder = await Directory.systemTemp.createTemp('ordo_upgrade');
    addTearDown(() => folder.delete(recursive: true));
    final file = File('${folder.path}/ordo.sqlite');

    // As version 9 left it: without the last day with XP.
    final before = AppDatabase(NativeDatabase(file));
    await before.customStatement(
      'ALTER TABLE local_user_stats DROP COLUMN last_activity',
    );
    await before.customStatement(
      'INSERT INTO local_user_stats '
      '(user_id, total_xp, current_streak, longest_streak) '
      "VALUES ('u', 120, 3, 5)",
    );
    await before.customStatement('PRAGMA user_version = 9');
    await before.close();

    final after = AppDatabase(NativeDatabase(file));
    addTearDown(after.close);
    final stats = await LocalUserStatsRepository(after).watch().first;
    expect(stats.totalXp, 120);
    expect(stats.lastActivity, isNull);
    await after
        .update(after.localUserStats)
        .write(
          const LocalUserStatsCompanion(lastActivity: Value('2026-12-22')),
        );
    final next = await LocalUserStatsRepository(after).watch().first;
    expect(next.lastActivity, DateTime(2026, 12, 22));
  });
}
