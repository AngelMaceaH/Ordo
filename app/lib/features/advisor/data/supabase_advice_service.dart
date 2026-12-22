import 'package:ordo/features/advisor/domain/advice.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final class SupabaseAdviceService implements AdviceService {
  SupabaseAdviceService(this._client);

  final SupabaseClient _client;

  @override
  Future<String> explain({
    required String question,
    required List<String> facts,
    required List<PastQuestion> history,
  }) async {
    try {
      final response = await _client.functions
          .invoke(
            'purchase-advice',
            body: {
              'question': question,
              'facts': facts,
              'history': [
                for (final h in history)
                  {'question': h.question, 'answer': h.answer},
              ],
            },
          )
          .timeout(const Duration(seconds: 25));
      final data = response.data;
      if (data is Map && data['advice'] is String) {
        return data['advice'] as String;
      }
      throw const FormatException('Unexpected purchase-advice response');
    } on FunctionException catch (e) {
      if (e.status == 429) throw const AdviceLimitReached();
      rethrow;
    }
  }
}
