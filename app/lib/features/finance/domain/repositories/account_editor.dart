import 'package:ordo/features/finance/domain/account_draft.dart';

enum AccountEditFailureReason { invalid, network }

final class AccountEditFailure implements Exception {
  const AccountEditFailure(this.reason, [this.cause]);

  final AccountEditFailureReason reason;
  final Object? cause;

  @override
  String toString() => 'AccountEditFailure($reason)';
}

/// Account changes go straight to the server (rarely done, and the server
/// validates them); the local mirror catches up on the next pull.
abstract interface class AccountEditor {
  Future<void> create(AccountDraft draft);
  Future<void> update(String id, AccountDraft draft);
  Future<void> archive(String id);
}
