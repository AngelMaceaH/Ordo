import 'package:flutter/services.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/home_widgets/domain/home_widgets.dart';

/// Talks to `WidgetChannelHandler.kt`.
final class ChannelHomeWidgets implements HomeWidgets {
  const ChannelHomeWidgets();

  static const _channel = MethodChannel('ordo/widgets');

  static String? _day(DateTime? day) => day == null ? null : dayKey(day);

  @override
  Future<void> tellSpend(SpendLeft? left, {required bool hidden}) =>
      _channel.invokeMethod<void>('tellSpend', {
        'left': left?.minor,
        'payday': _day(left?.payday),
        'hidden': hidden,
      });

  @override
  Future<void> tellStreak(StreakNow? streak) =>
      _channel.invokeMethod<void>('tellStreak', {
        'streak': streak?.days,
        'last': _day(streak?.last),
        'level': streak?.level.level ?? 1,
        'into': streak?.level.xpIntoLevel ?? 0,
        'size': streak?.level.xpForLevel ?? 1,
      });

  @override
  Future<void> tellNight(NightSlept? night) =>
      _channel.invokeMethod<void>('tellNight', {
        'day': _day(night?.day),
        'minutes': night?.minutes ?? 0,
        'enough': enoughSleep,
        'text': night == null ? null : sleepText(night.minutes),
        'verdict': night == null ? null : sleepVerdict(night.minutes),
      });

  @override
  Future<void> tellWeight(LastWeight? weight) =>
      _channel.invokeMethod<void>('tellWeight', {
        'day': _day(weight?.day),
        'text': weight?.text,
        'target': weight?.target,
      });

  @override
  Future<bool> alwaysShows() async =>
      await _channel.invokeMethod<bool>('alwaysShows') ?? false;

  @override
  Future<void> setAlwaysShows({required bool on}) =>
      _channel.invokeMethod<void>('setAlwaysShows', on);

  @override
  Future<WidgetTarget?> takeOpened() async {
    final name = await _channel.invokeMethod<String>('takeOpened');
    return WidgetTarget.values.asNameMap()[name];
  }

  @override
  Future<bool> add(HomeWidgetKind kind) async =>
      await _channel.invokeMethod<bool>('add', kind.name) ?? false;
}
