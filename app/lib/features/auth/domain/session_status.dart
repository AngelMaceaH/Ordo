enum SessionStatus { loading, error, signedOut, needsOnboarding, ready }

abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String login = '/login';
  static const String onboarding = '/onboarding';
  static const String home = '/';

  /// What needs the user: movements to review and payments coming up.
  static const String pending = '/pending';

  /// Asking whether a purchase is a good idea.
  static const String advisor = '/advisor';
  static const String accounts = '/accounts';
  static const String movements = '/movements';
  static const String reports = '/reports';
  static const String loans = '/loans';
  static const String budget = '/budget';
  static const String recurring = '/recurring';
  static const String goals = '/goals';
  static const String monthClose = '/month-close';

  /// How to share out the salary.
  static const String payday = '/payday';

  /// Habits of the day and the weight.
  static const String fitness = '/fitness';
  static const String fitnessTraining = '/fitness/training';
  static const String fitnessSleep = '/fitness/sleep';
  static const String fitnessFood = '/fitness/food';
  static const String fitnessProgress = '/fitness/progress';

  /// What the XP buys, and where it came from.
  static const String rewards = '/xp';
  static const String level = '/xp/level';

  /// Goals that are neither money nor health.
  static const String life = '/life';
  static const String lifeDone = '/life/done';
  static const String settings = '/settings';

  /// Old address of the capture page, now a section of [settings].
  static const String capture = '/capture';
}

/// Decides where the router should send the user for a given session state.
/// Returns `null` to stay on [location].
String? redirectFor(SessionStatus status, String location) {
  final target = switch (status) {
    SessionStatus.loading || SessionStatus.error => AppRoutes.splash,
    SessionStatus.signedOut => AppRoutes.login,
    SessionStatus.needsOnboarding => AppRoutes.onboarding,
    SessionStatus.ready => null,
  };
  if (target != null) return location == target ? null : target;

  const gated = {AppRoutes.splash, AppRoutes.login, AppRoutes.onboarding};
  return gated.contains(location) ? AppRoutes.home : null;
}
