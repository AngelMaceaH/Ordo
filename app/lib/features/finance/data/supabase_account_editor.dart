import 'package:ordo/features/finance/domain/account_draft.dart';
import 'package:ordo/features/finance/domain/repositories/account_editor.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final class SupabaseAccountEditor implements AccountEditor {
  SupabaseAccountEditor(this._client);

  final SupabaseClient _client;

  @override
  Future<void> create(AccountDraft draft) =>
      _run(() => _client.from('accounts').insert(draft.toRow()));

  @override
  Future<void> update(String id, AccountDraft draft) =>
      _run(() => _client.from('accounts').update(draft.toRow()).eq('id', id));

  @override
  Future<void> archive(String id) => _run(
    () => _client
        .from('accounts')
        .update({'archived_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id),
  );

  Future<void> _run(Future<void> Function() op) async {
    try {
      await op();
    } on PostgrestException catch (e) {
      final code = e.code ?? '';
      throw AccountEditFailure(
        code.startsWith('22') || code.startsWith('23')
            ? AccountEditFailureReason.invalid
            : AccountEditFailureReason.network,
        e,
      );
    } on Exception catch (e) {
      throw AccountEditFailure(AccountEditFailureReason.network, e);
    }
  }
}
