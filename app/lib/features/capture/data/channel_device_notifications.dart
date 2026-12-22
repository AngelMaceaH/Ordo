import 'package:flutter/services.dart';
import 'package:ordo/features/capture/domain/device_notifications.dart';

/// Talks to `NotificationChannelHandler.kt`.
final class ChannelDeviceNotifications implements DeviceNotifications {
  const ChannelDeviceNotifications();

  static const _channel = MethodChannel('ordo/notifications');

  @override
  Future<NotificationStatus> status(String userId) async {
    final m = (await _channel.invokeMapMethod<String, Object?>('status', {
      'userId': userId,
    }))!;
    return NotificationStatus(
      access: m['access']! as bool,
      unrestrictedBattery: m['unrestrictedBattery']! as bool,
      apps: (m['apps']! as Map<Object?, Object?>).cast<String, String>(),
    );
  }

  @override
  Future<List<InstalledApp>> installedApps() async {
    final list = await _channel.invokeListMethod<Map<Object?, Object?>>(
      'installedApps',
    );
    return [
      for (final m in list ?? const <Map<Object?, Object?>>[])
        InstalledApp(id: m['app']! as String, label: m['label']! as String),
    ];
  }

  @override
  Future<void> setApps(String userId, Map<String, String> apps) =>
      _channel.invokeMethod('setApps', {'userId': userId, 'apps': apps});

  @override
  Future<List<PendingNotification>> pending(
    String userId, {
    int limit = 50,
  }) async {
    final list = await _channel.invokeListMethod<Map<Object?, Object?>>(
      'pending',
      {'userId': userId, 'limit': limit},
    );
    return [
      for (final m in list ?? const <Map<Object?, Object?>>[])
        PendingNotification(
          id: m['id']! as String,
          app: m['app']! as String,
          institution: m['institution']! as String,
          title: m['title']! as String,
          text: m['text']! as String,
          postedAt: DateTime.fromMillisecondsSinceEpoch(
            m['postedAt']! as int,
            isUtc: true,
          ),
        ),
    ];
  }

  @override
  Future<void> markSent(List<String> ids) =>
      _channel.invokeMethod('markSent', {'ids': ids});

  @override
  Future<bool> needsUpload(String userId, Uri url) async =>
      (await _channel.invokeMethod<bool>('needsUpload', {
        'userId': userId,
        'url': '$url',
      }))!;

  @override
  Future<void> setUpload(String userId, Uri url, String key) =>
      _channel.invokeMethod('setUpload', {
        'userId': userId,
        'url': '$url',
        'key': key,
      });

  @override
  Future<void> clearUpload() => _channel.invokeMethod('clearUpload');

  @override
  Future<void> openAccessSettings() =>
      _channel.invokeMethod('openAccessSettings');

  @override
  Future<void> openAppSettings() => _channel.invokeMethod('openAppSettings');
}
