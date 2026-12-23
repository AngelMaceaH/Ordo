import 'package:flutter/services.dart';
import 'package:ordo/features/fitness/domain/sleep_night.dart';

/// Talks to `ScreenActivity.kt`.
final class ChannelPhoneActivity implements PhoneActivity {
  const ChannelPhoneActivity();

  static const _channel = MethodChannel('ordo/activity');

  @override
  Future<bool?> allowed() => _channel.invokeMethod<bool>('allowed');

  @override
  Future<void> openSettings() => _channel.invokeMethod<void>('openSettings');

  @override
  Future<List<PhoneUse>> uses(DateTime from, DateTime to) async {
    // Each event is two numbers: when it was and its type.
    final raw =
        await _channel.invokeListMethod<int>('events', {
          'from': from.millisecondsSinceEpoch,
          'to': to.millisecondsSinceEpoch,
        }) ??
        const [];
    return phoneUses([
      for (var i = 0; i + 1 < raw.length; i += 2)
        if (ScreenEvent.of(raw[i + 1]) case final event?)
          (DateTime.fromMillisecondsSinceEpoch(raw[i]), event),
    ], to);
  }
}
