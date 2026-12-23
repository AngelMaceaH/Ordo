import 'package:flutter/services.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/habit_reminder.dart';

/// Talks to `ReminderChannelHandler.kt`.
final class ChannelHabitReminder implements HabitReminder {
  const ChannelHabitReminder();

  static const _channel = MethodChannel('ordo/reminder');

  @override
  Future<ReminderTime?> time() async {
    final minutes = await _channel.invokeMethod<int>('time');
    return minutes == null ? null : (hour: minutes ~/ 60, minute: minutes % 60);
  }

  @override
  Future<bool> set(ReminderTime time) async =>
      await _channel.invokeMethod<bool>('set', {
        'minutes': time.hour * 60 + time.minute,
      }) ??
      false;

  @override
  Future<void> turnOff() => _channel.invokeMethod<void>('turnOff');

  @override
  Future<void> setQuietThrough(DateTime? day) => _channel.invokeMethod<void>(
    'quiet',
    {'through': day == null ? null : dayKey(day)},
  );
}
