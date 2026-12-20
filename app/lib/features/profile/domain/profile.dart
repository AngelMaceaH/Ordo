import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';

export 'package:ordo/features/finance/domain/entities/account.dart'
    show AccountKind;

@immutable
final class Profile {
  const Profile({
    required this.id,
    required this.displayName,
    required this.defaultCurrency,
    required this.onboarded,
  });

  final String id;
  final String displayName;
  final Currency defaultCurrency;
  final bool onboarded;
}

final class ProfileFailure implements Exception {
  const ProfileFailure(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => 'ProfileFailure($message)';
}

abstract interface class ProfileRepository {
  Future<Profile> fetch(String userId);

  /// Saves the profile and creates the first account in one transaction.
  Future<void> completeOnboarding({
    required String displayName,
    required Currency currency,
    required String accountName,
    required AccountKind accountKind,
  });
}
