import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/features/alerts/data/channel_window_presence.dart';
import 'package:ordo/features/alerts/domain/window_presence.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Null off Windows.
final windowPresenceProvider = Provider<WindowPresence?>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows
      ? const ChannelWindowPresence()
      : null,
);

const _prefKey = 'ordo.keepOpen';

/// Whether closing the window leaves Ordo running. On until the user turns
/// it off. Read once at start by the root widget, which applies it.
final keepOpenProvider = NotifierProvider<KeepOpen, bool>(KeepOpen.new);

class KeepOpen extends Notifier<bool> {
  @override
  bool build() {
    unawaited(_load());
    return true;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = prefs.getBool(_prefKey) ?? true;
    } on Exception {
      // No storage (tests): stays on.
    }
    await _apply();
  }

  Future<void> set({required bool enabled}) async {
    state = enabled;
    await _apply();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, enabled);
    } on Exception {
      // Keeps working for this session.
    }
  }

  Future<void> _apply() async {
    try {
      await ref.read(windowPresenceProvider)?.setKeepOpen(enabled: state);
    } on PlatformException {
      // The window closes as usual.
    }
  }
}

/// Windows itself keeps this one.
final startsWithWindowsProvider = FutureProvider<bool>(
  (ref) async =>
      await ref.watch(windowPresenceProvider)?.startsWithWindows() ?? false,
);
