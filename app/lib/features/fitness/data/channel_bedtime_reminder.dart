import 'package:flutter/services.dart';
import 'package:ordo/features/fitness/domain/bedtime.dart';

/// Talks to `ReminderChannelHandler.kt`.
final class ChannelBedtimeReminder implements BedtimeReminder {
  const ChannelBedtimeReminder();

  static const _channel = MethodChannel('ordo/reminder');

  @override
  Future<Bedtime?> times() async {
    final times = await _channel.invokeMapMethod<String, int>('bedtime');
    return switch (times) {
      {'screens': final screens, 'bed': final bed, 'wake': final wake} =>
        Bedtime(screens: screens, bed: bed, wake: wake),
      _ => null,
    };
  }

  @override
  Future<bool> set(Bedtime times) async =>
      await _channel.invokeMethod<bool>('setBedtime', {
        'screens': times.screens,
        'bed': times.bed,
        'wake': times.wake,
      }) ??
      false;

  @override
  Future<void> turnOff() => _channel.invokeMethod<void>('turnOffBedtime');
}
