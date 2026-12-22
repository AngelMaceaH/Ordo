import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/capture/domain/device_notifications.dart';
import 'package:ordo/features/capture/presentation/notification_providers.dart';
import 'package:ordo/features/capture/presentation/notification_settings.dart';

import 'fake_notifications.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  testWidgets('choosing, seeing and removing a bank app', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final device = FakeDevice();
    final inbox = FakeInbox()
      ..sent = [
        SentNotification(
          title: 'Aviso',
          text: 'Algo nuevo',
          postedAt: DateTime.utc(2026, 12, 22),
          outcome: CaptureOutcome.unparsed,
        ),
      ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserIdProvider.overrideWithValue('u'),
          deviceNotificationsProvider.overrideWithValue(device),
          notificationInboxProvider.overrideWithValue(inbox),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: NotificationSettings()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('aún no entiende'), findsOneWidget);
    expect(find.text('Sin app elegida'), findsNWidgets(5));

    await tester.tap(find.byKey(const Key('notifications.access')));
    expect(device.accessOpened, 1);

    await tester.tap(find.byKey(const Key('notifications.app.BAC')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('notifications.search')),
      'banco',
    );
    await tester.pump();
    expect(find.text('Chat'), findsNothing);
    await tester.tap(find.text('Banco de ejemplo'));
    await tester.pumpAndSettle();
    expect(device.apps, {'com.example.bank': 'BAC'});
    expect(find.text('Sin app elegida'), findsNWidgets(4));

    await tester.tap(find.byKey(const Key('notifications.app.BAC')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dejar de leer'));
    await tester.pumpAndSettle();
    expect(device.apps, isEmpty);
  });
}
