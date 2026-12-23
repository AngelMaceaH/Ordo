import 'package:flutter/material.dart';
import 'package:ordo/features/auth/domain/session_status.dart';

/// The parts of the app. Each has its own colors, menu and "+"; XP is earned
/// in the first two and spent in the third.
enum AppModule {
  finance(
    'Control Monetario',
    Icons.account_balance_wallet_outlined,
    AppRoutes.home,
  ),
  fitness('Bienestar', Icons.fitness_center, AppRoutes.fitness),
  xp('Recompensas', Icons.emoji_events_outlined, AppRoutes.rewards);

  const AppModule(this.label, this.icon, this.home);

  final String label;
  final IconData icon;

  /// Where choosing it goes.
  final String home;

  /// The module of the page at [location]. Null for the settings and the
  /// chat, which belong to all of them.
  static AppModule? of(String location) => switch (location) {
    AppRoutes.settings || AppRoutes.advisor => null,
    AppRoutes.fitness ||
    AppRoutes.fitnessTraining ||
    AppRoutes.fitnessSleep ||
    AppRoutes.fitnessFood ||
    AppRoutes.fitnessProgress => fitness,
    AppRoutes.rewards || AppRoutes.level => xp,
    _ => finance,
  };
}
