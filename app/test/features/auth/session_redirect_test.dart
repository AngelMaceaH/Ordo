import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/features/auth/domain/session_status.dart';

void main() {
  test('loading and error go to splash', () {
    expect(redirectFor(SessionStatus.loading, '/'), AppRoutes.splash);
    expect(redirectFor(SessionStatus.error, '/login'), AppRoutes.splash);
    expect(redirectFor(SessionStatus.loading, AppRoutes.splash), isNull);
  });

  test('signed out always lands on login', () {
    expect(redirectFor(SessionStatus.signedOut, '/'), AppRoutes.login);
    expect(
      redirectFor(SessionStatus.signedOut, AppRoutes.onboarding),
      AppRoutes.login,
    );
    expect(redirectFor(SessionStatus.signedOut, AppRoutes.login), isNull);
  });

  test('not onboarded is forced into onboarding', () {
    expect(
      redirectFor(SessionStatus.needsOnboarding, '/'),
      AppRoutes.onboarding,
    );
    expect(
      redirectFor(SessionStatus.needsOnboarding, AppRoutes.onboarding),
      isNull,
    );
  });

  test('ready users leave gated screens and stay elsewhere', () {
    expect(redirectFor(SessionStatus.ready, AppRoutes.login), AppRoutes.home);
    expect(redirectFor(SessionStatus.ready, AppRoutes.splash), AppRoutes.home);
    expect(
      redirectFor(SessionStatus.ready, AppRoutes.onboarding),
      AppRoutes.home,
    );
    expect(redirectFor(SessionStatus.ready, '/'), isNull);
  });
}
