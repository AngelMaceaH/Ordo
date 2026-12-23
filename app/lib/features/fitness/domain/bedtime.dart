import 'package:meta/meta.dart';

/// The three times of every night, in minutes after midnight. The limits are
/// the ones of `BedtimeTimes` in Kotlin, which refuses the rest.
@immutable
final class Bedtime {
  const Bedtime({required this.screens, required this.bed, required this.wake});

  /// Eight hours in bed, which leave the seven an adult needs after falling
  /// asleep, and half an hour without screens before them.
  factory Bedtime.forWaking(int wake) => Bedtime(
    screens: (wake - _inBed - _windDown) % day,
    bed: (wake - _inBed) % day,
    wake: wake,
  );

  static const int day = 24 * 60;
  static const int _inBed = 8 * 60;
  static const int _windDown = 30;

  /// When the screens go off, when to sleep and when to get up.
  final int screens;
  final int bed;
  final int wake;

  /// Minutes in bed.
  int get night => (wake - bed) % day;
  int get _calm => (bed - screens) % day;

  bool get isValid =>
      _calm > 0 && _calm <= 4 * 60 && night >= 4 * 60 && night <= 14 * 60;

  /// Another time to sleep, with the screens off as long before as now.
  Bedtime sleepingAt(int bed) =>
      Bedtime(screens: (bed - _calm) % day, bed: bed, wake: wake);

  Bedtime screensOffAt(int screens) =>
      Bedtime(screens: screens, bed: bed, wake: wake);

  @override
  bool operator ==(Object other) =>
      other is Bedtime &&
      other.screens == screens &&
      other.bed == bed &&
      other.wake == wake;

  @override
  int get hashCode => Object.hash(screens, bed, wake);
}

/// The notices of the phone to turn the screens off and to sleep, which
/// insist while it is still used. They come also with Ordo closed.
abstract interface class BedtimeReminder {
  /// Null when it is off.
  Future<Bedtime?> times();

  /// Turns it on. False when the user does not let Ordo notify.
  Future<bool> set(Bedtime times);
  Future<void> turnOff();
}
