import 'package:flutter/material.dart';
import 'package:ordo/features/auth/domain/session_status.dart';

/// The parts of the app. Each has its own colors, menu and "+"; XP is earned
/// in the first two and spent in the third.
enum AppModule {
  finance(
    'Control Monetario',
    'Cuentas, gastos, presupuestos y metas',
    Icons.account_balance_wallet_outlined,
    AppRoutes.home,
  ),
  fitness(
    'Bienestar',
    'Ejercicio, sueño, comida y hábitos',
    Icons.fitness_center,
    AppRoutes.fitness,
  ),
  xp(
    'Recompensas',
    'Tu nivel y los premios que canjeas',
    Icons.emoji_events_outlined,
    AppRoutes.rewards,
  ),
  life(
    'Metas de vida',
    'Lo que quieres lograr, paso a paso',
    Icons.flag_outlined,
    AppRoutes.life,
  );

  const AppModule(this.label, this.about, this.icon, this.home);

  final String label;

  /// What is in it, for the menu.
  final String about;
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
    AppRoutes.life || AppRoutes.lifeDone => life,
    _ => finance,
  };
}
