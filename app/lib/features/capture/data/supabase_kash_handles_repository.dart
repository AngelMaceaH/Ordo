import 'package:ordo/features/capture/domain/kash_handles.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final class SupabaseKashHandlesRepository implements KashHandlesRepository {
  SupabaseKashHandlesRepository(this._client);

  final SupabaseClient _client;

  String get _userId {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw const KashHandlesFailure('signed out');
    return id;
  }

  @override
  Future<List<String>> fetch() async {
    try {
      final row = await _client
          .from('profiles')
          .select('kash_handles')
          .eq('id', _userId)
          .maybeSingle();
      return [...?(row?['kash_handles'] as List<dynamic>?)?.cast<String>()];
    } on KashHandlesFailure {
      rethrow;
    } on Exception catch (e) {
      throw KashHandlesFailure(e);
    }
  }

  @override
  Future<void> save(List<String> handles) async {
    try {
      await _client
          .from('profiles')
          .update({'kash_handles': handles})
          .eq('id', _userId);
    } on KashHandlesFailure {
      rethrow;
    } on Exception catch (e) {
      throw KashHandlesFailure(e);
    }
  }
}
