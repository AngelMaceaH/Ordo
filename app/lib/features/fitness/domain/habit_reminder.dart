/// The daily reminder of the phone.
typedef ReminderTime = ({int hour, int minute});

/// Shown by the phone also with Ordo closed.
abstract interface class HabitReminder {
  /// Its time; null when it is off.
  Future<ReminderTime?> time();

  /// Turns it on. False when the user does not let Ordo notify.
  Future<bool> set(ReminderTime time);
  Future<void> turnOff();

  /// No reminder up to and including [day]: there is nothing left to mark.
  /// Null when there is.
  Future<void> setQuietThrough(DateTime? day);
}
