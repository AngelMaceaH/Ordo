import 'package:ordo/features/capture/domain/capture_alias.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final class SupabaseCaptureAliasRepository implements CaptureAliasRepository {
  SupabaseCaptureAliasRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<String?> fetchAlias() async {
    try {
      // RLS returns only the signed-in user's alias.
      final row = await _client
          .from('capture_aliases')
          .select('alias')
          .eq('active', true)
          .maybeSingle();
      return row?['alias'] as String?;
    } on PostgrestException catch (e) {
      throw CaptureAliasFailure(CaptureAliasFailureReason.network, e);
    } on Exception catch (e) {
      throw CaptureAliasFailure(CaptureAliasFailureReason.network, e);
    }
  }

  @override
  Future<String> claim(String alias) async {
    try {
      final result = await _client.rpc<String>(
        'claim_capture_alias',
        params: {'p_alias': alias.trim().toLowerCase()},
      );
      return result;
    } on PostgrestException catch (e) {
      throw CaptureAliasFailure(switch (e.code) {
        '23505' => CaptureAliasFailureReason.taken,
        '22023' => CaptureAliasFailureReason.invalid,
        _ => CaptureAliasFailureReason.network,
      }, e);
    } on Exception catch (e) {
      throw CaptureAliasFailure(CaptureAliasFailureReason.network, e);
    }
  }
}
