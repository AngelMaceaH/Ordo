import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/features/lock/data/local_device_auth.dart';
import 'package:ordo/features/lock/domain/device_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Null off phones: the lock does not exist there.
final deviceAuthProvider = Provider<DeviceAuth?>(
  (ref) =>
      !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)
      ? const LocalDeviceAuth()
      : null,
);

const _prefKey = 'ordo.appLock';

@immutable
final class LockStatus {
  const LockStatus({
    required this.enabled,
    required this.locked,
    this.loaded = true,
    this.problem,
  });

  /// The user's choice; on until they turn it off.
  final bool enabled;

  /// Nothing of the user may show. Only while [enabled].
  final bool locked;

  /// Whether the saved choice was already read.
  final bool loaded;

  /// Why the last attempt did not unlock.
  final AuthOutcome? problem;
}

/// The app's lock: closed at start and each time the app is left.
final appLockProvider = NotifierProvider<AppLock, LockStatus>(AppLock.new);

class AppLock extends Notifier<LockStatus> {
  Future<AuthOutcome>? _asking;

  bool get asking => _asking != null;

  @override
  LockStatus build() {
    if (ref.watch(deviceAuthProvider) == null) {
      return const LockStatus(enabled: false, locked: false);
    }
    unawaited(_load());
    return const LockStatus(enabled: true, locked: true, loaded: false);
  }

  Future<void> _load() async {
    var enabled = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled = prefs.getBool(_prefKey) ?? true;
    } on Exception {
      // Unknown choice: stay locked.
    }
    if (!ref.mounted) return;
    state = LockStatus(enabled: enabled, locked: enabled && state.locked);
  }

  /// The app is no longer on screen.
  void leave() {
    if (!state.enabled || state.locked) return;
    state = const LockStatus(enabled: true, locked: true);
  }

  /// Asks for the phone's owner and opens the app.
  Future<AuthOutcome> unlock() async {
    final outcome = await _ask('Usa tu huella o el PIN de tu teléfono.');
    if (outcome != AuthOutcome.success && ref.mounted && state.locked) {
      state = LockStatus(enabled: true, locked: true, problem: outcome);
    }
    return outcome;
  }

  /// Opens without asking, only when the phone has nothing to ask for: who
  /// could remove its screen lock could also have opened Ordo with it.
  void enterWithoutScreenLock() {
    if (state.problem == AuthOutcome.noScreenLock) _open();
  }

  /// The user has just written their password.
  void passwordAccepted() => _open();

  /// Turning it on or off also asks, so that nobody else can do it.
  Future<AuthOutcome> setEnabled({required bool enabled}) async {
    final outcome = await _ask(
      enabled ? 'Confirma para activar el bloqueo.' : 'Confirma para quitarlo.',
    );
    final allowed =
        outcome == AuthOutcome.success ||
        (!enabled && outcome == AuthOutcome.noScreenLock);
    if (!allowed || !ref.mounted) return outcome;
    state = LockStatus(enabled: enabled, locked: false);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, enabled);
    } on Exception {
      // Keeps working for this session.
    }
    return AuthOutcome.success;
  }

  void _open() {
    if (state.locked) state = const LockStatus(enabled: true, locked: false);
  }

  Future<AuthOutcome> _ask(String reason) async {
    final auth = ref.read(deviceAuthProvider);
    if (auth == null) return AuthOutcome.failed;
    if (_asking case final asking?) {
      // Only reachable when its prompt is gone without an answer.
      await auth.cancel();
      return asking;
    }
    try {
      final outcome = await (_asking = auth.authenticate(reason));
      if (outcome == AuthOutcome.success && ref.mounted) _open();
      return outcome;
    } finally {
      _asking = null;
    }
  }
}
