import 'package:meta/meta.dart';
import 'package:ordo/core/util/dates.dart';

/// When the phone was used: unlocked and with its screen on.
typedef PhoneUse = ({DateTime from, DateTime to});

/// What the phone tells about its screen, the only thing asked of it.
enum ScreenEvent {
  on,
  off,
  locked,
  unlocked;

  /// The number Android gives each one; null for any other.
  static ScreenEvent? of(int type) => switch (type) {
    15 => on,
    16 => off,
    17 => locked,
    18 => unlocked,
    // Turned off. That it is on again comes after its screen says so.
    26 => off,
    _ => null,
  };
}

/// The uses in [events], in order. A screen lit by a notification, or looked
/// at without unlocking it, is not one. The last is still going on when the
/// phone was not locked again before [now].
List<PhoneUse> phoneUses(
  Iterable<(DateTime, ScreenEvent)> events,
  DateTime now,
) {
  final out = <PhoneUse>[];
  var lit = false;
  // A phone without a lock never says that it was unlocked.
  var locked = false;
  DateTime? from;
  void end(DateTime at) {
    if (from case final start? when at.isAfter(start)) {
      out.add((from: start, to: at));
    }
    from = null;
  }

  for (final (at, event) in events) {
    switch (event) {
      case ScreenEvent.on:
        lit = true;
      case ScreenEvent.off:
        lit = false;
      case ScreenEvent.locked:
        locked = true;
      case ScreenEvent.unlocked:
        locked = false;
    }
    if (lit && !locked) {
      from ??= at;
    } else {
      end(at);
    }
  }
  end(now);
  return out;
}

/// A night as the phone tells it: it was not used while the user slept.
@immutable
final class SleepNight {
  const SleepNight(this.stretches);

  /// Each time asleep, in order. Never empty.
  final List<PhoneUse> stretches;

  DateTime get asleep => stretches.first.from;
  DateTime get awake => stretches.last.to;

  /// Asleep, without the times awake in between.
  int get minutes =>
      stretches.fold(0, (sum, s) => sum + s.to.difference(s.from).inMinutes);

  /// The times awake in the middle of the night.
  List<PhoneUse> get breaks => [
    for (var i = 1; i < stretches.length; i++)
      (from: stretches[i - 1].to, to: stretches[i].from),
  ];
}

/// Rests shorter than this are not sleep: who gets up at night and leaves the
/// phone for a moment.
const Duration _shortest = Duration(minutes: 45);

/// The least that looks like the sleep of a night.
const Duration _mainSleep = Duration(hours: 2);

/// The night before [day], out of when the phone was not used. [bed] and
/// [wake] are the usual times, in minutes after midnight: they tell the night
/// from an evening of television or a morning at work. Null when the phone
/// does not remember that night or, at [now], it is not over.
SleepNight? sleepNight(
  DateTime day,
  List<PhoneUse> uses, {
  required DateTime now,
  int bed = 22 * 60,
  int wake = 6 * 60,
}) {
  final wakes = DateTime(day.year, day.month, day.day, 0, wake);
  // Who looks at the phone at two is still going back to sleep.
  if (now.isBefore(wakes.subtract(const Duration(hours: 1)))) return null;
  // The last time the clock said so before getting up.
  final before = bed < wake ? day : addDays(day, -1);
  final beds = DateTime(before.year, before.month, before.day, 0, bed);
  final rests = <PhoneUse>[
    for (var i = 1; i < uses.length; i++)
      if (uses[i].from.difference(uses[i - 1].to) >= _shortest)
        (from: uses[i - 1].to, to: uses[i].from),
  ];

  bool starts(PhoneUse r, DateTime from, DateTime to) =>
      !r.from.isBefore(from) && r.from.isBefore(to);

  // Who sleeps early or gets home late still slept once, and long.
  PhoneUse? main;
  for (final r in rests) {
    if (!starts(r, beds.subtract(const Duration(hours: 3)), wakes)) continue;
    if (main == null ||
        r.to.difference(r.from) > main.to.difference(main.from)) {
      main = r;
    }
  }
  if (main == null || main.to.difference(main.from) < _mainSleep) return null;
  final from = beds.subtract(const Duration(hours: 1));
  // After getting up the phone rests because of the shower, not of sleep.
  final to = wakes.subtract(const Duration(minutes: 30));
  return SleepNight([
    for (final r in rests)
      if (r == main || starts(r, from, to)) r,
  ]);
}

/// Tells when the phone was used, with the access the user gives it in the
/// settings of the phone. What it tells stays on the phone.
abstract interface class PhoneActivity {
  /// Null when the phone cannot tell.
  Future<bool?> allowed();
  Future<void> openSettings();

  /// The phone only remembers a few days.
  Future<List<PhoneUse>> uses(DateTime from, DateTime to);
}
