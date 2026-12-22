import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/capture/presentation/notification_providers.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('notifications exist only on Android', () {
    for (final platform in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = platform;
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final android = platform == TargetPlatform.android;
      expect(container.read(deviceNotificationsProvider) != null, android);
      if (!android) {
        // Needs no session nor server, so sync works as before.
        expect(container.read(notificationUploaderProvider), isNull);
      }
    }
  });
}
