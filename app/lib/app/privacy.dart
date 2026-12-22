import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _prefKey = 'ordo.hideAmounts';

/// Whether headline amounts show as "••••" (eye button on the home page).
/// Saved on this device.
final hideAmountsProvider = NotifierProvider<HideAmounts, bool>(
  HideAmounts.new,
);

class HideAmounts extends Notifier<bool> {
  @override
  bool build() {
    unawaited(_load());
    return false;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = prefs.getBool(_prefKey) ?? false;
    } on Exception {
      // No storage (tests): amounts stay visible.
    }
  }

  Future<void> toggle() async {
    state = !state;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, state);
    } on Exception {
      // Keeps working for this session.
    }
  }
}

/// [text] or, when hidden, the currency symbol and four dots.
String masked(String text, {required bool hidden, String symbol = 'L'}) =>
    hidden ? '$symbol ••••' : text;
