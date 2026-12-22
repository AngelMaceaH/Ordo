/// How asking the phone for its owner ended.
enum AuthOutcome {
  success,

  /// The person closed the prompt.
  canceled,

  /// The system closed it, for example because the app was left.
  interrupted,

  /// Too many failed attempts.
  lockedOut,

  /// The phone has no PIN, pattern, password nor biometrics to ask for.
  noScreenLock,
  failed,
}

/// Fingerprint or face, with the phone's own PIN or pattern as a fallback.
abstract interface class DeviceAuth {
  /// Never throws.
  Future<AuthOutcome> authenticate(String reason);

  /// Ends the prompt in progress, if any.
  Future<void> cancel();
}
