import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/capture/data/channel_device_notifications.dart';
import 'package:ordo/features/capture/data/supabase_notification_inbox.dart';
import 'package:ordo/features/capture/domain/device_notifications.dart';

/// Null where the system does not let an app read notifications (Windows,
/// iPhone): the feature does not exist there.
final deviceNotificationsProvider = Provider<DeviceNotifications?>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const ChannelDeviceNotifications()
      : null,
);

final notificationInboxProvider = Provider<NotificationInbox>(
  (ref) => SupabaseNotificationInbox(ref.watch(supabaseClientProvider)),
);
