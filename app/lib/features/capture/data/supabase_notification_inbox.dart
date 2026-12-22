import 'package:ordo/core/config/env.dart';
import 'package:ordo/features/capture/domain/device_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final class SupabaseNotificationInbox implements NotificationInbox {
  SupabaseNotificationInbox(this._client);

  final SupabaseClient _client;

  @override
  Uri get uploadUrl =>
      Uri.parse('${Env.supabaseUrl}/functions/v1/ingest-notifications');

  @override
  Future<String> createUploadKey() =>
      _client.rpc<String>('create_capture_device');

  @override
  Future<List<String>> send(List<PendingNotification> batch) async {
    final response = await _client.functions.invoke(
      'ingest-notifications',
      body: {
        'notifications': [
          for (final n in batch)
            {
              'id': n.id,
              'app': n.app,
              'institution': n.institution,
              'title': n.title,
              'text': n.text,
              'posted_at': n.postedAt.toUtc().toIso8601String(),
            },
        ],
      },
    );
    final data = response.data;
    if (data is! Map || data['results'] is! List) {
      throw const FormatException('Unexpected ingest-notifications response');
    }
    return [
      for (final r in (data['results'] as List).cast<Map<String, dynamic>>())
        if (r['status'] != 'error') r['id'] as String,
    ];
  }

  @override
  Future<List<SentNotification>> recent({int limit = 20}) async {
    // RLS returns only the signed-in user's rows.
    final rows = await _client
        .from('raw_captures')
        .select('subject, body_text, received_at, status, error')
        .eq('source', 'notification')
        .order('received_at', ascending: false)
        .limit(limit);
    return [
      for (final r in rows)
        SentNotification(
          title: r['subject'] as String? ?? '',
          text: r['body_text'] as String? ?? '',
          postedAt: DateTime.parse(r['received_at'] as String),
          outcome: CaptureOutcome.values.byName(r['status'] as String),
          reason: r['error'] as String?,
        ),
    ];
  }
}
