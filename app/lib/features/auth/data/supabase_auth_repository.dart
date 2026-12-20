import 'package:ordo/features/auth/domain/auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

final class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._auth);

  final sb.GoTrueClient _auth;

  @override
  AuthUser? get currentUser => _map(_auth.currentUser);

  @override
  Stream<AuthUser?> watchUser() async* {
    yield currentUser;
    yield* _auth.onAuthStateChange
        .map((state) => _map(state.session?.user))
        .distinct();
  }

  @override
  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
  }) => _guard(() async {
    final res = await _auth.signUp(email: email.trim(), password: password);
    return res.session != null
        ? SignUpOutcome.signedIn
        : SignUpOutcome.confirmationRequired;
  });

  @override
  Future<void> signIn({required String email, required String password}) =>
      _guard(
        () => _auth.signInWithPassword(email: email.trim(), password: password),
      );

  @override
  Future<void> signOut() => _guard(_auth.signOut);

  static AuthUser? _map(sb.User? user) =>
      user == null ? null : AuthUser(id: user.id, email: user.email);

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on sb.AuthRetryableFetchException catch (e) {
      throw AuthFailure(AuthFailureReason.network, e);
    } on sb.AuthWeakPasswordException catch (e) {
      throw AuthFailure(AuthFailureReason.weakPassword, e);
    } on sb.AuthException catch (e) {
      throw AuthFailure(_reasonFor(e.code), e);
    }
  }

  static AuthFailureReason _reasonFor(String? code) => switch (code) {
    'invalid_credentials' => AuthFailureReason.invalidCredentials,
    'user_already_exists' || 'email_exists' => AuthFailureReason.emailInUse,
    'weak_password' => AuthFailureReason.weakPassword,
    'email_not_confirmed' => AuthFailureReason.emailNotConfirmed,
    'over_request_rate_limit' ||
    'over_email_send_rate_limit' => AuthFailureReason.rateLimited,
    _ => AuthFailureReason.unknown,
  };
}
