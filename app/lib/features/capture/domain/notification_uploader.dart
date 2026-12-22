import 'package:ordo/features/capture/domain/device_notifications.dart';

/// Moves notifications from the phone's queue to the server. They leave the
/// queue only once the server has them, so being offline loses nothing, and
/// the server ignores repeated ids.
final class NotificationUploader {
  NotificationUploader(this._device, this._inbox, this._userId);

  final DeviceNotifications _device;
  final NotificationInbox _inbox;
  final String _userId;

  Future<void>? _running;

  /// Never throws: what could not be sent waits for the next call.
  Future<void> upload() =>
      _running ??= _drain().whenComplete(() => _running = null);

  /// Lets the phone send by itself while the app is closed.
  Future<void> _enableBackground() async {
    try {
      final url = _inbox.uploadUrl;
      if (!await _device.needsUpload(_userId, url)) return;
      await _device.setUpload(_userId, url, await _inbox.createUploadKey());
    } on Object {
      return; // Tried again on the next sync; the app still sends.
    }
  }

  Future<void> _drain() async {
    await _enableBackground();
    try {
      while (true) {
        final batch = await _device.pending(_userId);
        if (batch.isEmpty) return;
        final done = await _inbox.send(batch);
        await _device.markSent(done);
        // Some were not accepted: leave the rest of the queue for later.
        if (done.length < batch.length) return;
      }
    } on Object {
      return; // Offline or server unavailable.
    }
  }
}
