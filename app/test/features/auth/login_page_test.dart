import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/features/auth/domain/auth_repository.dart';
import 'package:ordo/features/auth/presentation/login_page.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';

final class _FakeAuthRepository implements AuthRepository {
  AuthFailure? failWith;
  SignUpOutcome signUpOutcome = SignUpOutcome.signedIn;
  final List<String> calls = [];

  @override
  AuthUser? get currentUser => null;

  @override
  Stream<AuthUser?> watchUser() => Stream.value(null);

  @override
  Future<void> signIn({required String email, required String password}) {
    calls.add('signIn:$email');
    final failure = failWith;
    return failure == null ? Future.value() : Future.error(failure);
  }

  @override
  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
  }) async {
    calls.add('signUp:$email');
    return signUpOutcome;
  }

  @override
  Future<void> signOut() async {}
}

void main() {
  late _FakeAuthRepository repo;

  Future<void> pump(WidgetTester tester) {
    // Desktop-sized window so the whole form is on screen.
    tester.view
      ..physicalSize = const Size(1400, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: LoginPage()),
      ),
    );
  }

  setUp(() => repo = _FakeAuthRepository());

  testWidgets('does not call the backend with invalid input', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pump();

    expect(find.text('Escribe tu correo'), findsOneWidget);
    expect(repo.calls, isEmpty);
  });

  testWidgets('shows a friendly message on wrong credentials', (tester) async {
    repo.failWith = const AuthFailure(AuthFailureReason.invalidCredentials);
    await pump(tester);
    await tester.enterText(find.byKey(const Key('login.email')), 'a@b.com');
    await tester.enterText(
      find.byKey(const Key('login.password')),
      'password123',
    );
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pumpAndSettle();

    expect(repo.calls, ['signIn:a@b.com']);
    expect(find.text('Correo o contraseña incorrectos.'), findsOneWidget);
  });

  testWidgets('sign up asks to confirm email when required', (tester) async {
    repo.signUpOutcome = SignUpOutcome.confirmationRequired;
    await pump(tester);
    await tester.tap(find.text('¿Nuevo en Ordo? Crea una cuenta'));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('login.email')), 'a@b.com');
    await tester.enterText(
      find.byKey(const Key('login.password')),
      'password123',
    );
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pumpAndSettle();

    expect(repo.calls, ['signUp:a@b.com']);
    expect(
      find.text('Te enviamos un correo para confirmar tu cuenta.'),
      findsOneWidget,
    );
  });
}
