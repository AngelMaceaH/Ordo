import 'package:meta/meta.dart';

/// Banks whose app notifications Ordo can read. Same names as the accounts'
/// institutions and the capture backend; Kash is an app, not an account.
const List<String> notificationInstitutions = [
  'BAC',
  'Banpaís',
  'ELGA',
  'Ficohsa',
  'Kash',
];

@immutable
final class InstalledApp {
  const InstalledApp({required this.id, required this.label});

  /// Android package name.
  final String id;
  final String label;
}

@immutable
final class NotificationStatus {
  const NotificationStatus({
    required this.access,
    required this.unrestrictedBattery,
    required this.apps,
  });

  /// The user granted Ordo "notification access" in Android.
  final bool access;

  /// Android will not stop Ordo to save battery.
  final bool unrestrictedBattery;

  /// Chosen apps: package name to bank.
  final Map<String, String> apps;
}

/// A bank notification waiting on the phone to be sent.
@immutable
final class PendingNotification {
  const PendingNotification({
    required this.id,
    required this.app,
    required this.institution,
    required this.title,
    required this.text,
    required this.postedAt,
  });

  final String id;
  final String app;
  final String institution;
  final String title;
  final String text;
  final DateTime postedAt;
}

/// The phone's notification reader. It keeps reading with the app closed and
/// queues what it reads. Exists only on Android.
abstract interface class DeviceNotifications {
  Future<NotificationStatus> status(String userId);

  Future<List<InstalledApp>> installedApps();

  /// Replaces the chosen apps (package name to bank).
  Future<void> setApps(String userId, Map<String, String> apps);

  /// Oldest first. The server takes at most 50 at a time.
  Future<List<PendingNotification>> pending(String userId, {int limit = 50});

  Future<void> markSent(List<String> ids);

  /// Whether the phone still lacks a key to send to [url] with the app
  /// closed. False while no app is chosen.
  Future<bool> needsUpload(String userId, Uri url);

  Future<void> setUpload(String userId, Uri url, String key);

  /// Stops sending with the app closed, e.g. on sign-out.
  Future<void> clearUpload();

  Future<void> openAccessSettings();

  Future<void> openAppSettings();
}

/// What the server made of a notification already sent.
enum CaptureOutcome { parsed, unparsed, ignored, failed }

@immutable
final class SentNotification {
  const SentNotification({
    required this.title,
    required this.text,
    required this.postedAt,
    required this.outcome,
    this.reason,
  });

  final String title;
  final String text;
  final DateTime postedAt;
  final CaptureOutcome outcome;

  /// Why it did not become a movement, when known.
  final String? reason;
}

abstract interface class NotificationInbox {
  /// Where the phone sends with the app closed.
  Uri get uploadUrl;

  /// A new key that only allows sending this user's notifications.
  Future<String> createUploadKey();

  /// Sends a batch and returns the ids the server is done with; the others
  /// must be sent again. Throws when the server cannot be reached.
  Future<List<String>> send(List<PendingNotification> batch);

  /// Newest first.
  Future<List<SentNotification>> recent({int limit = 20});
}
