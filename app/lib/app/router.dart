import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/shell.dart';
import 'package:ordo/features/advisor/presentation/advisor_page.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/login_page.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/auth/presentation/splash_page.dart';
import 'package:ordo/features/finance/presentation/accounts_page.dart';
import 'package:ordo/features/finance/presentation/loans_page.dart';
import 'package:ordo/features/finance/presentation/movements_page.dart';
import 'package:ordo/features/fitness/presentation/fitness_page.dart';
import 'package:ordo/features/fitness/presentation/food_page.dart';
import 'package:ordo/features/fitness/presentation/progress_page.dart';
import 'package:ordo/features/fitness/presentation/sleep_page.dart';
import 'package:ordo/features/fitness/presentation/training_page.dart';
import 'package:ordo/features/home/presentation/home_page.dart';
import 'package:ordo/features/home/presentation/pending_page.dart';
import 'package:ordo/features/life/presentation/life_page.dart';
import 'package:ordo/features/planning/presentation/budget_page.dart';
import 'package:ordo/features/planning/presentation/goals_page.dart';
import 'package:ordo/features/planning/presentation/month_close_page.dart';
import 'package:ordo/features/planning/presentation/payday_page.dart';
import 'package:ordo/features/planning/presentation/recurring_page.dart';
import 'package:ordo/features/profile/presentation/onboarding_page.dart';
import 'package:ordo/features/reports/presentation/reports_page.dart';
import 'package:ordo/features/rewards/presentation/level_page.dart';
import 'package:ordo/features/rewards/presentation/rewards_page.dart';
import 'package:ordo/features/settings/presentation/settings_page.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final status = ValueNotifier<SessionStatus>(ref.read(sessionStatusProvider));
  ref.listen(sessionStatusProvider, (_, next) => status.value = next);

  final router = GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: status,
    redirect: (_, state) => redirectFor(status.value, state.matchedLocation),
    routes: [
      GoRoute(path: AppRoutes.splash, builder: (_, _) => const SplashPage()),
      GoRoute(path: AppRoutes.login, builder: (_, _) => const LoginPage()),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (_, _) => const OnboardingPage(),
      ),
      ShellRoute(
        builder: (_, state, child) =>
            AppShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(
            path: AppRoutes.home,
            pageBuilder: (_, state) => _fade(state, const HomePage()),
          ),
          GoRoute(
            path: AppRoutes.pending,
            pageBuilder: (_, state) => _fade(state, const PendingPage()),
          ),
          GoRoute(
            path: AppRoutes.advisor,
            pageBuilder: (_, state) => _fade(state, const AdvisorPage()),
          ),
          GoRoute(
            path: AppRoutes.accounts,
            pageBuilder: (_, state) => _fade(state, const AccountsPage()),
          ),
          GoRoute(
            path: AppRoutes.movements,
            pageBuilder: (_, state) => _fade(state, const MovementsPage()),
          ),
          GoRoute(
            path: AppRoutes.reports,
            pageBuilder: (_, state) => _fade(state, const ReportsPage()),
          ),
          GoRoute(
            path: AppRoutes.loans,
            pageBuilder: (_, state) => _fade(state, const LoansPage()),
          ),
          GoRoute(
            path: AppRoutes.budget,
            pageBuilder: (_, state) => _fade(state, const BudgetPage()),
          ),
          GoRoute(
            path: AppRoutes.recurring,
            pageBuilder: (_, state) => _fade(state, const RecurringPage()),
          ),
          GoRoute(
            path: AppRoutes.goals,
            pageBuilder: (_, state) => _fade(state, const GoalsPage()),
          ),
          GoRoute(
            path: AppRoutes.monthClose,
            pageBuilder: (_, state) => _fade(state, const MonthClosePage()),
          ),
          GoRoute(
            path: AppRoutes.payday,
            pageBuilder: (_, state) => _fade(state, const PaydayPage()),
          ),
          GoRoute(
            path: AppRoutes.life,
            pageBuilder: (_, state) => _fade(state, const LifePage()),
          ),
          GoRoute(
            path: AppRoutes.lifeDone,
            pageBuilder: (_, state) => _fade(state, const LifeDonePage()),
          ),
          GoRoute(
            path: AppRoutes.fitness,
            pageBuilder: (_, state) => _fade(state, const FitnessPage()),
          ),
          GoRoute(
            path: AppRoutes.fitnessTraining,
            pageBuilder: (_, state) => _fade(state, const TrainingPage()),
          ),
          GoRoute(
            path: AppRoutes.fitnessSleep,
            pageBuilder: (_, state) => _fade(state, const SleepPage()),
          ),
          GoRoute(
            path: AppRoutes.fitnessFood,
            pageBuilder: (_, state) => _fade(state, const FoodPage()),
          ),
          GoRoute(
            path: AppRoutes.fitnessProgress,
            pageBuilder: (_, state) => _fade(state, const ProgressPage()),
          ),
          GoRoute(
            path: AppRoutes.rewards,
            pageBuilder: (_, state) => _fade(state, const RewardsPage()),
          ),
          GoRoute(
            path: AppRoutes.level,
            pageBuilder: (_, state) => _fade(state, const LevelPage()),
          ),
          GoRoute(
            path: AppRoutes.settings,
            pageBuilder: (_, state) => _fade(state, const SettingsPage()),
          ),
          GoRoute(
            path: AppRoutes.capture,
            redirect: (_, _) => AppRoutes.settings,
          ),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    status.dispose();
  });
  return router;
});

/// Pages cross-fade instead of sliding like pushed ones.
Page<void> _fade(GoRouterState state, Widget child) =>
    CustomTransitionPage<void>(
      key: state.pageKey,
      transitionDuration: const Duration(milliseconds: 200),
      reverseTransitionDuration: const Duration(milliseconds: 150),
      child: child,
      transitionsBuilder: (_, animation, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      ),
    );
