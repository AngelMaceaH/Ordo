import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/alerts/domain/pending_alerts.dart';
import 'package:ordo/features/alerts/domain/system_alerts.dart';
import 'package:ordo/features/alerts/presentation/alert_providers.dart';
import 'package:ordo/features/alerts/presentation/alert_settings.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

final class _FakeAlerts implements SystemAlerts {
  final shown = <Alert>[];
  bool works = true;

  @override
  Future<bool> show(Alert alert) async {
    shown.add(alert);
    return works;
  }

  @override
  Stream<void> get opened => const Stream.empty();
}

class _Session extends Notifier<SessionStatus> {
  @override
  SessionStatus build() => SessionStatus.ready;

  // A setter would hide that this is a test control.
  // ignore: use_setters_to_change_properties
  void put(SessionStatus status) => state = status;
}

final _session = NotifierProvider<_Session, SessionStatus>(_Session.new);

Transaction _tx(
  String id, {
  String? merchant = 'FARMACIA SOL',
  TransactionDirection direction = TransactionDirection.expense,
}) => Transaction(
  id: id,
  userId: 'u',
  direction: direction,
  amount: const Money(12345, Currency.hnl),
  occurredAt: DateTime.utc(2026, 12, 22),
  source: TransactionSource.notification,
  status: TransactionStatus.pendingReview,
  merchant: merchant,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('only Windows shows notices', () {
    for (final platform in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = platform;
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        container.read(systemAlertsProvider) != null,
        platform == TargetPlatform.windows,
      );
    }
  });

  test('says what came in, without the amount when amounts are hidden', () {
    final amount = const Money(12345, Currency.hnl).format();
    String title(List<Transaction> fresh, {bool hide = false}) =>
        pendingAlert(fresh, hideAmounts: hide).title;
    expect(title([_tx('1')]), 'Gasto de $amount: FARMACIA SOL');
    expect(title([_tx('1')], hide: true), 'Gasto: FARMACIA SOL');
    expect(
      title([
        _tx('1', merchant: null, direction: TransactionDirection.income),
      ]),
      'Ingreso de $amount',
    );
    expect(title([_tx('1'), _tx('2')]), '2 movimientos nuevos por revisar');
  });

  group('while the app is open', () {
    late _FakeAlerts alerts;
    late StreamController<List<Transaction>> pending;
    late ProviderContainer container;

    setUp(() {
      alerts = _FakeAlerts();
      pending = StreamController();
      container = ProviderContainer(
        overrides: [
          systemAlertsProvider.overrideWithValue(alerts),
          sessionStatusProvider.overrideWith((ref) => ref.watch(_session)),
          authUserProvider.overrideWith((_) => const Stream.empty()),
          pendingReviewProvider.overrideWith((_) => pending.stream),
        ],
      )..listen(pendingAlertsProvider, (_, _) {});
      addTearDown(container.dispose);
    });

    Future<void> emit(List<Transaction> items) async {
      pending.add(items);
      await pumpEventQueue();
    }

    test('notifies once about each movement that arrives', () async {
      await emit([_tx('old')]);
      expect(alerts.shown, isEmpty);
      await emit([_tx('new'), _tx('old')]);
      expect(alerts.shown, hasLength(1));
      await emit([_tx('old')]);
      await emit([_tx('new'), _tx('old')]);
      expect(alerts.shown, hasLength(1));
    });

    test('misses nothing while the session is checked again', () async {
      await emit([]);
      container.read(_session.notifier).put(SessionStatus.loading);
      await pumpEventQueue();
      await emit([_tx('new')]);
      expect(alerts.shown, isEmpty);
      container.read(_session.notifier).put(SessionStatus.ready);
      await pumpEventQueue();
      expect(alerts.shown, hasLength(1));
    });

    test('stays quiet when turned off, and does not catch up later', () async {
      await emit([]);
      final enabled = container.read(alertsEnabledProvider.notifier);
      await enabled.set(enabled: false);
      await emit([_tx('a')]);
      await enabled.set(enabled: true);
      await emit([_tx('a'), _tx('b')]);
      expect(alerts.shown, hasLength(1));
    });
  });

  testWidgets('settings: test notice, advice when blocked, and switch', (
    tester,
  ) async {
    final alerts = _FakeAlerts();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [systemAlertsProvider.overrideWithValue(alerts)],
        child: const MaterialApp(home: Scaffold(body: AlertSettings())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('alerts.test')));
    await tester.pump();
    expect(alerts.shown, hasLength(1));
    expect(find.byType(SnackBar), findsNothing);

    alerts.works = false;
    await tester.tap(find.byKey(const Key('alerts.test')));
    await tester.pump();
    expect(find.byType(SnackBar), findsOneWidget);

    await tester.tap(find.byKey(const Key('alerts.enabled')));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('ordo.alerts'), isFalse);
    expect(
      tester.widget<TextButton>(find.byKey(const Key('alerts.test'))).onPressed,
      isNull,
    );
  });
}
