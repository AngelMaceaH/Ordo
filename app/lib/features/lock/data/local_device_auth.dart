import 'package:flutter/services.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:ordo/features/lock/domain/device_auth.dart';

/// Uses the phone implementations of `local_auth` directly: the main package
/// would also add its Windows plugin, and Windows has no lock.
final class LocalDeviceAuth implements DeviceAuth {
  const LocalDeviceAuth();

  @override
  Future<AuthOutcome> authenticate(String reason) async {
    try {
      final done = await LocalAuthPlatform.instance.authenticate(
        localizedReason: reason,
        authMessages: const [
          AndroidAuthMessages(
            signInTitle: 'Ordo',
            signInHint: '',
          ),
        ],
        // The phone's PIN or pattern stays available, and a recognized face
        // needs no second tap.
        options: const AuthenticationOptions(sensitiveTransaction: false),
      );
      return done ? AuthOutcome.success : AuthOutcome.failed;
    } on LocalAuthException catch (e) {
      return outcomeFor(e.code);
    } on PlatformException {
      return AuthOutcome.failed;
    } on MissingPluginException {
      return AuthOutcome.failed;
    }
  }

  @override
  Future<void> cancel() async {
    try {
      await LocalAuthPlatform.instance.stopAuthentication();
    } on PlatformException {
      // There was nothing to end.
    }
  }

  static AuthOutcome outcomeFor(LocalAuthExceptionCode code) => switch (code) {
    LocalAuthExceptionCode.userCanceled ||
    LocalAuthExceptionCode.timeout => AuthOutcome.canceled,
    LocalAuthExceptionCode.systemCanceled => AuthOutcome.interrupted,
    LocalAuthExceptionCode.temporaryLockout ||
    LocalAuthExceptionCode.biometricLockout => AuthOutcome.lockedOut,
    LocalAuthExceptionCode.noCredentialsSet => AuthOutcome.noScreenLock,
    _ => AuthOutcome.failed,
  };
}
