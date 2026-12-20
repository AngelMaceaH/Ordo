import 'package:meta/meta.dart';

@immutable
final class AuthUser {
  const AuthUser({required this.id, required this.email});

  final String id;
  final String? email;

  @override
  bool operator ==(Object other) =>
      other is AuthUser && other.id == id && other.email == email;

  @override
  int get hashCode => Object.hash(id, email);
}

enum SignUpOutcome {
  /// The user is signed in right away.
  signedIn,

  /// The project requires email confirmation before the first sign-in.
  confirmationRequired,
}

enum AuthFailureReason {
  invalidCredentials,
  emailInUse,
  weakPassword,
  emailNotConfirmed,
  rateLimited,
  network,
  unknown,
}

final class AuthFailure implements Exception {
  const AuthFailure(this.reason, [this.cause]);

  final AuthFailureReason reason;
  final Object? cause;

  @override
  String toString() => 'AuthFailure($reason)';
}

/// Port for authentication. Implementations throw [AuthFailure] only.
abstract interface class AuthRepository {
  AuthUser? get currentUser;

  /// Emits the current user on listen and on every sign-in / sign-out.
  Stream<AuthUser?> watchUser();

  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
  });

  Future<void> signIn({required String email, required String password});

  Future<void> signOut();
}
