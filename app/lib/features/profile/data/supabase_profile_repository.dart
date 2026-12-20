import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/profile/domain/profile.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Profile> fetch(String userId) async {
    try {
      final row = await _client
          .from('profiles')
          .select('id, display_name, default_currency, onboarded_at')
          .eq('id', userId)
          .single();
      return Profile(
        id: row['id'] as String,
        displayName: row['display_name'] as String,
        defaultCurrency: Currency.fromCode(row['default_currency'] as String),
        onboarded: row['onboarded_at'] != null,
      );
    } on PostgrestException catch (e) {
      throw ProfileFailure('No se pudo cargar el perfil', e);
    }
  }

  @override
  Future<void> completeOnboarding({
    required String displayName,
    required Currency currency,
    required String accountName,
    required AccountKind accountKind,
  }) async {
    try {
      await _client.rpc<void>(
        'complete_onboarding',
        params: {
          'p_display_name': displayName.trim(),
          'p_currency': currency.code,
          'p_account_name': accountName.trim(),
          'p_account_kind': accountKind.name,
        },
      );
    } on PostgrestException catch (e) {
      throw ProfileFailure('No se pudo guardar', e);
    }
  }
}
