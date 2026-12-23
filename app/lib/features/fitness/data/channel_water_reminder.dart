import 'package:flutter/services.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/water_reminder.dart';

/// "Ya tomé 1 vaso"
String waterButton(WaterToday water) =>
    'Ya tomé ${water.step > 1 || water.unit.isNotEmpty ? water.step : ''} '
            '${unitFor(water.unit, water.step)}'
        .trim();

/// Talks to `ReminderChannelHandler.kt`.
final class ChannelWaterReminder implements WaterReminder {
  const ChannelWaterReminder();

  static const _channel = MethodChannel('ordo/reminder');

  @override
  Future<WaterTimes?> times() async {
    final times = await _channel.invokeMapMethod<String, int>('water');
    return switch (times) {
      {'from': final from, 'to': final to, 'every': final every} => WaterTimes(
        from: from,
        to: to,
        every: every,
      ),
      _ => null,
    };
  }

  @override
  Future<bool> set(WaterTimes times) async =>
      await _channel.invokeMethod<bool>('setWater', {
        'from': times.from,
        'to': times.to,
        'every': times.every,
      }) ??
      false;

  @override
  Future<void> turnOff() => _channel.invokeMethod<void>('turnOffWater');

  @override
  Future<void> tell(WaterToday? water) =>
      _channel.invokeMethod<void>('tellWater', {
        'day': dayKey(water?.day ?? DateTime.now()),
        'amount': water?.amount ?? 0,
        'goal': water?.goal ?? 0,
        'step': water?.step ?? 1,
        'unit': water?.unit ?? '',
        'button': water == null ? '' : waterButton(water),
      });

  @override
  Future<Map<DateTime, int>> answered() async => {
    for (final e
        in (await _channel.invokeMapMethod<String, int>('waterAnswered') ??
                const <String, int>{})
            .entries)
      DateTime.parse(e.key): e.value,
  };

  @override
  Future<void> forget(Map<DateTime, int> taps) =>
      _channel.invokeMethod<void>('forgetWater', {
        for (final e in taps.entries) dayKey(e.key): e.value,
      });
}
