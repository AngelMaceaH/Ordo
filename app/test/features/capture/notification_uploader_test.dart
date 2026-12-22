import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/features/capture/domain/notification_uploader.dart';

import 'fake_notifications.dart';

void main() {
  test('sends the whole queue in batches and marks it sent', () async {
    final device = FakeDevice(queued: 120);
    final inbox = FakeInbox();
    await NotificationUploader(device, inbox, 'u').upload();
    expect(inbox.batches.map((b) => b.length), [50, 50, 20]);
    expect(device.queue, isEmpty);
  });

  test('offline keeps the queue and does not throw', () async {
    final device = FakeDevice(queued: 2);
    final inbox = FakeInbox()..offline = true;
    final uploader = NotificationUploader(device, inbox, 'u');
    await uploader.upload();
    expect(device.queue, hasLength(2));

    inbox.offline = false;
    await uploader.upload();
    expect(device.queue, isEmpty);
  });

  test('what the server did not accept stays, without looping', () async {
    final device = FakeDevice(queued: 3);
    final inbox = FakeInbox()..rejected = {'n1'};
    await NotificationUploader(device, inbox, 'u').upload();
    expect(device.queue.map((n) => n.id), ['n1']);
    expect(inbox.batches, hasLength(1));
  });

  test('concurrent calls share one upload', () async {
    final device = FakeDevice(queued: 1);
    final inbox = FakeInbox();
    final uploader = NotificationUploader(device, inbox, 'u');
    await Future.wait([uploader.upload(), uploader.upload()]);
    expect(inbox.batches, hasLength(1));
  });

  test('gets one key for sending with the app closed', () async {
    final device = FakeDevice();
    final inbox = FakeInbox();
    final uploader = NotificationUploader(device, inbox, 'u');
    await uploader.upload();
    expect(device.uploadKey, isNull, reason: 'no bank app chosen');

    device.apps = {'com.example.bank': 'BAC'};
    inbox.offline = true;
    await uploader.upload();
    expect(device.uploadKey, isNull);
    inbox.offline = false;
    await uploader.upload();
    await uploader.upload();
    expect(device.uploadKey, 'key1');
    expect(inbox.keys, 1);
  });
}
