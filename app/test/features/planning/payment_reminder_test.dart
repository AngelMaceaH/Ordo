import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/planning/domain/payment_reminder.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/planning/presentation/payment_reminder_card.dart';

import '../../support/sample_app.dart';

final class _Fake implements PaymentReminder {
  _Fake({this.allowed = true});

  final bool allowed;
  bool on = false;
  final told = <List<PaymentNotice>>[];

  @override
  Future<bool> isOn() async => on;
  @override
  Future<bool> turnOn() async => on = allowed;
  @override
  Future<void> turnOff() async => on = false;
  @override
  Future<void> tell(List<PaymentNotice> notices) async => told.add(notices);
}

DueItem _due(
  String label,
  DateTime day, {
  DueKind kind = DueKind.recurring,
  bool income = false,
}) => DueItem(
  kind: kind,
  label: label,
  due: day,
  amount: const Money(100000, Currency.hnl),
  income: income,
);

void main() {
  setUpAll(loadSampleApp);

  final today = DateTime(2026, 12, 23, 15);

  test('it tells three days before and on the day', () {
    final all = paymentNotices([
      _due('Visa', DateTime(2026, 12, 28), kind: DueKind.card),
    ], today);
    expect(all.map((n) => n.day), [
      DateTime(2026, 12, 25),
      DateTime(2026, 12, 28),
    ]);
    expect(all.first.title, 'Tarjeta Visa vence en 3 días');
    expect(all.last.title, 'Tarjeta Visa vence hoy');
  });

  test('past notices and income are left out', () {
    final all = paymentNotices([
      _due('Internet', DateTime(2026, 12, 24)),
      _due('Salario', DateTime(2027), income: true),
    ], today);
    expect(all.single.day, DateTime(2026, 12, 24));
  });

  test('the payments of a day share one notice, without amounts', () {
    final all = paymentNotices([
      _due('Internet', DateTime(2027, 1, 3)),
      _due('Préstamo', DateTime(2027, 1, 6), kind: DueKind.loan),
    ], today);
    final both = all.singleWhere((n) => n.day == DateTime(2027, 1, 3));
    expect(both.title, 'Tienes 2 pagos cerca');
    expect(both.text, 'Internet vence hoy\nPréstamo vence en 3 días');
    expect(all.any((n) => '${n.title}${n.text}'.contains('1,000')), isFalse);
  });

  for (final allowed in [true, false]) {
    testWidgets('Pendientes turns it on (allowed: $allowed)', (tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final fake = _Fake(allowed: allowed);
      final container = sampleContainer(payments: fake);
      addTearDown(container.dispose);
      container.listen(paymentRemindersProvider, (_, _) {});
      await tester.pumpWidget(SampleApp(container: container));
      await tester.pumpAndSettle();
      container.read(routerProvider).go(AppRoutes.pending);
      await tester.pumpAndSettle();
      // The card and the fixed payment, not the salary.
      expect(fake.told.last, isNotEmpty);
      expect(
        fake.told.last.any((n) => '${n.title}${n.text}'.contains('Salario')),
        isFalse,
      );

      final toggle = find.byKey(const Key('payments.on'));
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(fake.on, allowed);
      expect(tester.widget<Switch>(toggle).value, allowed);
      expect(
        find.textContaining('Permite las notificaciones'),
        allowed ? findsNothing : findsOneWidget,
      );
      if (!allowed) return;
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(fake.on, isFalse);
    });
  }
}
