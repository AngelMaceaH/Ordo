import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/data/sync/supabase_sync_remote.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('asks for the oldest changes first', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final orders = <String?>[];
    server.listen((request) async {
      orders.add(request.uri.queryParameters['order']);
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(<Object>[]));
      await request.response.close();
    });
    final client = SupabaseClient('http://127.0.0.1:${server.port}', 'key');
    final remote = SupabaseSyncRemote(client);
    await remote.transactionsChangedSince(null, limit: 500);
    await remote.accountsChangedSince('2026-12-01', limit: 500);
    await remote.rowsChangedSince('habits', null, limit: 500);
    // The cursor moves to the last row of each page: newest first, it would
    // stay behind, and more than one page would never end.
    expect(orders, hasLength(3));
    expect(orders, everyElement(startsWith('updated_at.asc')));
    await client.dispose();
    await server.close(force: true);
  });
}
