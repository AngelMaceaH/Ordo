import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/login_page.dart';
import 'package:ordo/features/capture/presentation/notification_providers.dart';
import 'package:ordo/features/capture/presentation/notification_settings.dart';
import 'package:ordo/features/lock/domain/device_auth.dart';
import 'package:ordo/features/profile/presentation/onboarding_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/capture/fake_notifications.dart';
import '../features/lock/fake_device_auth.dart';
import '../features/updates/fake_updates.dart';
import '../support/sample_app.dart';

/// A phone: its screen, what the keyboard takes and how big its text is.
typedef _Phone = ({Size size, double keyboard, double text});

const List<_Phone> _phones = [
  (size: Size(320, 568), keyboard: 230, text: 1),
  (size: Size(360, 640), keyboard: 290, text: 1),
  (size: Size(360, 640), keyboard: 290, text: 1.3),
  (size: Size(393, 851), keyboard: 340, text: 1.3),
  // The biggest letters of Android.
  (size: Size(360, 780), keyboard: 300, text: 2),
];

/// The status bar, and Android's three buttons.
const double _top = 28;
const double _bottom = 48;

String _name(_Phone p) =>
    '${p.size.width.round()}x${p.size.height.round()} px, text x${p.text}';

/// Every window with something to save or to choose: where it is, what is
/// tapped to open it, and its button.
final List<(String, String, List<Finder>, Finder)> windows = [
  for (final kind in ['Gasto', 'Ingreso', 'Transferencia'])
    (
      kind,
      AppRoutes.home,
      [_key('shell.add'), find.text(kind)],
      _key('tx.save'),
    ),
  (
    'account',
    AppRoutes.accounts,
    [_key('accounts.add')],
    _key('account.save'),
  ),
  (
    'edit account',
    AppRoutes.accounts,
    [_key('account.visa')],
    _key('account.save'),
  ),
  (
    'filters',
    AppRoutes.movements,
    [_key('movements.filters')],
    find.text('Listo'),
  ),
  ('debt', AppRoutes.loans, [_key('loans.add')], _key('loans.debt.save')),
  (
    'link a payment',
    AppRoutes.loans,
    [_key('loans.more.Carlos'), find.textContaining('Vincular').first],
    find.text('Cancelar'),
  ),
  (
    'delete a loan',
    AppRoutes.loans,
    [_key('loans.more.Carlos'), _key('loans.delete.Carlos')],
    _key('loans.delete.confirm'),
  ),
  (
    'category',
    AppRoutes.budget,
    [_key('budget.addCategory')],
    _key('category.save'),
  ),
  (
    'limit',
    AppRoutes.budget,
    [_key('budget.limit.Comida')],
    _key('budget.save'),
  ),
  (
    'category movements',
    AppRoutes.budget,
    [_key('budget.category.Comida')],
    find.text('Listo'),
  ),
  (
    'suggested limits',
    AppRoutes.budget,
    [_key('budget.suggest')],
    _key('budget.applySuggested'),
  ),
  (
    'fixed payment',
    AppRoutes.recurring,
    [_key('budget.addRecurring')],
    _key('recurring.save'),
  ),
  (
    'edit fixed payment',
    AppRoutes.recurring,
    [_key('recurring.Netflix')],
    _key('recurring.save'),
  ),
  ('goal', AppRoutes.goals, [_key('goals.add')], _key('goal.save')),
  (
    'edit goal',
    AppRoutes.goals,
    [_key('goal.Fondo de emergencia')],
    _key('goal.save'),
  ),
  (
    'weight',
    AppRoutes.fitness,
    [_key('shell.add')],
    _key('weight.save'),
  ),
  (
    'habit',
    AppRoutes.fitness,
    [_key('fitness.addHabit')],
    _key('habit.save'),
  ),
  (
    'habit amount',
    AppRoutes.fitness,
    [_key('fitness.addHabit'), find.text('Por cantidad')],
    _key('habit.save'),
  ),
  (
    'routine',
    AppRoutes.fitnessTraining,
    [_key('training.edit')],
    _key('training.save'),
  ),
  (
    'edit habit',
    AppRoutes.fitness,
    [_key('habit.edit.Ejercicio')],
    _key('habit.save'),
  ),
  (
    'weight settings',
    AppRoutes.fitnessProgress,
    [_key('progress.weightSettings')],
    _key('weightSettings.save'),
  ),
  ('life goal', AppRoutes.life, [_key('shell.add')], _key('life.goal.save')),
  (
    'edit life goal',
    AppRoutes.life,
    [_key('life.edit.Estudiar diseño')],
    _key('life.goal.save'),
  ),
  (
    'step',
    AppRoutes.life,
    [_key('life.addStep.Estudiar diseño')],
    _key('life.step.save'),
  ),
  (
    'edit step',
    AppRoutes.life,
    [_key('life.step.edit.Inscribirme')],
    _key('life.step.save'),
  ),
  ('reward', AppRoutes.rewards, [_key('shell.add')], _key('reward.save')),
  (
    'redeem',
    AppRoutes.rewards,
    [_key('reward.redeem.Café con postre')],
    _key('reward.redeem.confirm'),
  ),
  (
    'Kash',
    AppRoutes.settings,
    [find.text('Agrega tu usuario de Kash')],
    find.text('Guardar'),
  ),
];

Finder _key(String key) => find.byKey(Key(key));

void _hold(WidgetTester tester, _Phone phone) {
  tester.view
    ..physicalSize = phone.size
    ..devicePixelRatio = 1
    ..viewPadding = const FakeViewPadding(top: _top, bottom: _bottom);
  tester.platformDispatcher.textScaleFactorTestValue = phone.text;
  _keyboard(tester, 0);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// The keyboard covers the system's buttons too.
void _keyboard(WidgetTester tester, double height) => tester.view
  ..viewInsets = FakeViewPadding(bottom: height)
  ..padding = FakeViewPadding(top: _top, bottom: height > 0 ? 0 : _bottom);

/// [button] can be touched with nothing over it, as it is on screen now.
void _reachable(
  WidgetTester tester,
  Finder button,
  double covered,
  String why,
) {
  expect(tester.takeException(), isNull, reason: why);
  expect(button.hitTestable(), findsOneWidget, reason: why);
  final rect = tester.getRect(button);
  final free = tester.view.physicalSize.height - covered;
  expect(rect.bottom, lessThanOrEqualTo(free), reason: why);
  expect(rect.top, greaterThanOrEqualTo(_top), reason: why);
}

void main() {
  setUpAll(loadSampleApp);

  Future<ProviderContainer> open(WidgetTester tester, _Phone phone) async {
    _hold(tester, phone);
    final container = sampleContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    return container;
  }

  for (final phone in _phones) {
    for (final (name, route, taps, button) in windows) {
      testWidgets('$name: its button is in sight at ${_name(phone)}', (
        tester,
      ) async {
        final container = await open(tester, phone);
        container.read(routerProvider).go(route);
        await tester.pumpAndSettle();
        for (final tap in taps) {
          await tester.scrollUntilVisible(
            tap,
            200,
            scrollable: find.byType(Scrollable).hitTestable().first,
          );
          await tester.pumpAndSettle();
          await tester.tap(tap);
          await tester.pumpAndSettle();
        }
        _reachable(tester, button, _bottom, name);

        _keyboard(tester, phone.keyboard);
        await tester.pumpAndSettle();
        _reachable(tester, button, phone.keyboard, '$name with the keyboard');

        // And what is being written is not under it either.
        final all = find.descendant(
          of: find.byWidgetPredicate((w) => w is BottomSheet || w is Dialog),
          matching: find.byType(EditableText),
        );
        if (all.evaluate().isNotEmpty) {
          final fields = all.hitTestable();
          expect(fields, findsWidgets, reason: '$name: no field in sight');
          await tester.showKeyboard(fields.first);
          await tester.pumpAndSettle();
          expect(
            tester.getRect(fields.first).bottom,
            lessThanOrEqualTo(phone.size.height - phone.keyboard),
            reason: name,
          );
        }
        _reachable(tester, button, phone.keyboard, '$name while writing');
      });
    }

    testWidgets('the menu reaches every module at ${_name(phone)}', (
      tester,
    ) async {
      await open(tester, phone);
      await tester.tap(_key('shell.menu'));
      await tester.pumpAndSettle();
      _reachable(tester, _key('module.menu.close'), _bottom, 'close');
      _reachable(tester, _key('module.menu.settings'), _bottom, 'settings');
      await tester.scrollUntilVisible(
        _key('module.xp'),
        100,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
      await tester.pumpAndSettle();
      _reachable(tester, _key('module.xp'), _bottom, 'last module');
    });

    // Nothing is written in it, so without the keyboard.
    testWidgets('the week can be closed at ${_name(phone)}', (tester) async {
      final container = await open(tester, phone);
      container.read(routerProvider).go(AppRoutes.fitnessProgress);
      await tester.pumpAndSettle();
      await tester.tap(_key('progress.week'));
      await tester.pumpAndSettle();
      _reachable(tester, _key('week.done'), _bottom, 'week');
    });

    testWidgets('every page fits ${_name(phone)}', (tester) async {
      final container = await open(tester, phone);
      for (final route in sampleRoutes) {
        container.read(routerProvider).go(route);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: route);
        final list = find.byType(Scrollable).hitTestable();
        if (list.evaluate().isNotEmpty) {
          // By parts: what is skipped is never laid out.
          for (var i = 0; i < 8; i++) {
            await tester.drag(list.first, const Offset(0, -500));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: '$route, below');
          }
        }
        _keyboard(tester, phone.keyboard);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$route, keyboard');
        _keyboard(tester, 0);
      }
    });

    testWidgets('the chat is written over the keyboard at ${_name(phone)}', (
      tester,
    ) async {
      final container = await open(tester, phone);
      container.read(routerProvider).go(AppRoutes.advisor);
      await tester.pumpAndSettle();
      await tester.showKeyboard(_key('advisor.question'));
      _keyboard(tester, phone.keyboard);
      await tester.pumpAndSettle();
      _reachable(tester, _key('advisor.ask'), phone.keyboard, 'empty');
      await tester.enterText(
        _key('advisor.question'),
        '¿Puedo comprar unos zapatos de L 1,200?',
      );
      await tester.pump();
      await tester.tap(_key('advisor.ask'));
      await tester.pumpAndSettle();
      _reachable(tester, _key('advisor.ask'), phone.keyboard, 'talking');
      // The menu gives its place to the conversation.
      expect(_key('shell.add').hitTestable(), findsNothing);
    });

    testWidgets('the month closes in sight at ${_name(phone)}', (
      tester,
    ) async {
      _hold(tester, phone);
      final container = sampleContainer(celebrate: true);
      addTearDown(container.dispose);
      await tester.pumpWidget(SampleApp(container: container));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      _reachable(tester, _key('close.start'), _bottom, 'start');
      _reachable(tester, _key('close.detail'), _bottom, 'detail');
    });

    testWidgets('a new version is offered in sight at ${_name(phone)}', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      _hold(tester, phone);
      final container = sampleContainer(
        installer: FakeInstaller(),
        releases: FakeReleases(newRelease(notes: 'Muchas mejoras. ' * 40)),
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(SampleApp(container: container));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      _reachable(tester, _key('update.install'), _bottom, 'install');
      _reachable(tester, _key('update.later'), _bottom, 'later');
    });

    testWidgets('the lock screen fits ${_name(phone)}', (tester) async {
      SharedPreferences.setMockInitialValues({});
      _hold(tester, phone);
      final container = sampleContainer(
        deviceAuth: FakeDeviceAuth([AuthOutcome.lockedOut]),
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(SampleApp(container: container));
      await tester.pumpAndSettle();
      _reachable(tester, _key('lock.unlock'), _bottom, 'unlock');
      _reachable(tester, _key('lock.password'), _bottom, 'password');
      await tester.tap(_key('lock.password'));
      await tester.pumpAndSettle();
      _reachable(tester, _key('lock.signOut'), _bottom, 'sign out');
      _reachable(tester, find.text('Volver'), _bottom, 'back');
    });

    testWidgets('a bank app is picked over the keyboard at ${_name(phone)}', (
      tester,
    ) async {
      _hold(tester, phone);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserIdProvider.overrideWithValue('u'),
            deviceNotificationsProvider.overrideWithValue(FakeDevice()),
            notificationInboxProvider.overrideWithValue(FakeInbox()),
          ],
          child: MaterialApp(
            theme: OrdoTheme.of(OrdoPalette.dark),
            home: const Scaffold(
              body: SingleChildScrollView(child: NotificationSettings()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(_key('notifications.app.BAC'));
      await tester.tap(_key('notifications.app.BAC'));
      await tester.pumpAndSettle();
      _keyboard(tester, phone.keyboard);
      await tester.enterText(_key('notifications.search'), 'banco');
      await tester.pumpAndSettle();
      _reachable(tester, find.text('Cancelar'), phone.keyboard, 'cancel');
      expect(find.text('Chat'), findsNothing);
      await tester.ensureVisible(find.text('Banco de ejemplo'));
      await tester.pumpAndSettle();
      _reachable(tester, find.text('Banco de ejemplo'), phone.keyboard, 'app');
    });

    for (final (name, page, button) in const [
      ('login', LoginPage(), 'login.submit'),
      ('onboarding', OnboardingPage(), 'onboarding.submit'),
    ]) {
      testWidgets('$name can be sent at ${_name(phone)}', (tester) async {
        _hold(tester, phone);
        final container = sampleContainer();
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: OrdoTheme.of(OrdoPalette.dark),
              home: page,
            ),
          ),
        );
        await tester.pumpAndSettle();
        _keyboard(tester, phone.keyboard);
        await tester.pumpAndSettle();
        await tester.ensureVisible(_key(button));
        await tester.pumpAndSettle();
        _reachable(tester, _key(button), phone.keyboard, name);
      });
    }
  }

  testWidgets('pages and windows fit a phone on its side', (tester) async {
    final container = await open(tester, (
      size: const Size(740, 360),
      keyboard: 0,
      text: 1,
    ));
    for (final route in sampleRoutes) {
      container.read(routerProvider).go(route);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: route);
    }
  });
}
