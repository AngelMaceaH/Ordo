import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How the app picks light or dark.
enum Appearance {
  /// Light by day, dark by night (see [isDaytime]).
  auto('Automático', Icons.brightness_auto_outlined),
  light('Claro', Icons.light_mode_outlined),
  dark('Oscuro', Icons.dark_mode_outlined);

  const Appearance(this.label, this.icon);

  final String label;
  final IconData icon;

  Appearance get next => values[(index + 1) % values.length];
}

/// Day runs from 6:00 to 17:59 local time.
bool isDaytime(DateTime now) => now.hour >= 6 && now.hour < 18;

Brightness brightnessFor(Appearance a, DateTime now) => switch (a) {
  Appearance.light => Brightness.light,
  Appearance.dark => Brightness.dark,
  Appearance.auto => isDaytime(now) ? Brightness.light : Brightness.dark,
};

const _prefKey = 'ordo.appearance';

/// The user's choice, saved on this device.
final appearanceProvider = NotifierProvider<AppearanceController, Appearance>(
  AppearanceController.new,
);

class AppearanceController extends Notifier<Appearance> {
  @override
  Appearance build() {
    unawaited(_load());
    return Appearance.auto;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = Appearance.values.asNameMap()[prefs.getString(_prefKey)];
      if (saved != null) state = saved;
    } on Exception {
      // No storage (tests, first run): stay automatic.
    }
  }

  Future<void> set(Appearance a) async {
    state = a;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, a.name);
    } on Exception {
      // Keeps working for this session.
    }
  }
}

/// Ticks every minute, so automatic mode flips at 6:00 and 18:00.
final clockProvider = StreamProvider<DateTime>((ref) async* {
  yield DateTime.now();
  yield* Stream.periodic(const Duration(minutes: 1), (_) => DateTime.now());
});

/// Light or dark right now.
final brightnessProvider = Provider<Brightness>((ref) {
  final now = ref.watch(clockProvider).value ?? DateTime.now();
  return brightnessFor(ref.watch(appearanceProvider), now);
});
