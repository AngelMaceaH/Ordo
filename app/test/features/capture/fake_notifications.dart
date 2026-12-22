import 'package:ordo/features/capture/domain/device_notifications.dart';

class FakeDevice implements DeviceNotifications {
  FakeDevice({int queued = 0})
    : queue = [
        for (var i = 0; i < queued; i++)
          PendingNotification(
            id: 'n$i',
            app: 'com.example.bank',
            institution: 'BAC',
            title: 'Compra',
            text: 'L $i',
            postedAt: DateTime.utc(2026, 12, 22),
          ),
      ];

  final List<PendingNotification> queue;
  bool access = false;
  Map<String, String> apps = {};
  int accessOpened = 0;

  @override
  Future<NotificationStatus> status(String userId) async => NotificationStatus(
    access: access,
    unrestrictedBattery: false,
    apps: apps,
  );

  @override
  Future<List<InstalledApp>> installedApps() async => const [
    InstalledApp(id: 'com.example.chat', label: 'Chat'),
    InstalledApp(id: 'com.example.bank', label: 'Banco de ejemplo'),
  ];

  @override
  Future<void> setApps(String userId, Map<String, String> apps) async =>
      this.apps = apps;

  @override
  Future<List<PendingNotification>> pending(
    String userId, {
    int limit = 50,
  }) async => queue.take(limit).toList();

  @override
  Future<void> markSent(List<String> ids) async =>
      queue.removeWhere((n) => ids.contains(n.id));

  String? uploadKey;

  @override
  Future<bool> needsUpload(String userId, Uri url) async =>
      apps.isNotEmpty && uploadKey == null;

  @override
  Future<void> setUpload(String userId, Uri url, String key) async =>
      uploadKey = key;

  @override
  Future<void> clearUpload() async => uploadKey = null;

  @override
  Future<void> openAccessSettings() async => accessOpened++;

  @override
  Future<void> openAppSettings() async {}
}

class FakeInbox implements NotificationInbox {
  bool offline = false;
  Set<String> rejected = {};
  final List<List<PendingNotification>> batches = [];
  List<SentNotification> sent = [];
  int keys = 0;

  @override
  Uri get uploadUrl => Uri.parse('https://example.test/ingest');

  @override
  Future<String> createUploadKey() async {
    if (offline) throw Exception('offline');
    return 'key${++keys}';
  }

  @override
  Future<List<String>> send(List<PendingNotification> batch) async {
    if (offline) throw Exception('offline');
    batches.add(batch);
    return [
      for (final n in batch)
        if (!rejected.contains(n.id)) n.id,
    ];
  }

  @override
  Future<List<SentNotification>> recent({int limit = 20}) async => sent;
}
