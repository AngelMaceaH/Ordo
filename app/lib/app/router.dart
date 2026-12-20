import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/login_page.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/auth/presentation/splash_page.dart';
import 'package:ordo/features/capture/presentation/capture_page.dart';
import 'package:ordo/features/finance/presentation/accounts_page.dart';
import 'package:ordo/features/home/presentation/home_page.dart';
import 'package:ordo/features/profile/presentation/onboarding_page.dart';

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
      GoRoute(path: AppRoutes.home, builder: (_, _) => const HomePage()),
      GoRoute(path: AppRoutes.capture, builder: (_, _) => const CapturePage()),
      GoRoute(
        path: AppRoutes.accounts,
        builder: (_, _) => const AccountsPage(),
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    status.dispose();
  });
  return router;
});
