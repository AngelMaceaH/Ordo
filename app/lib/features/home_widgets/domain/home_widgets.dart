import 'package:ordo/features/gamification/domain/level_curve.dart';

/// What a tap on a widget opens. The names are the ones the widgets of
/// Android use.
enum WidgetTarget { home, expense, water, level, sleep, progress, weight }

enum HomeWidgetKind { spend, water, streak, sleep, weight }

/// What is left on the card, in HNL minor units, and until when.
typedef SpendLeft = ({int minor, DateTime? payday});

/// The streak up to `last`, the last day with XP, and the XP of the level.
typedef StreakNow = ({int days, DateTime? last, LevelProgress level});

/// The sleep of the night before `day`.
typedef NightSlept = ({DateTime day, int minutes});

/// The last weight and the target, as the user reads them.
typedef LastWeight = ({DateTime day, String text, String? target});

/// The widgets on the phone's home screen. The one of the water reads what
/// the water reminder already tells.
abstract interface class HomeWidgets {
  /// Null when there is nothing to work it out from. With `hidden`, the
  /// amount only shows for a moment, whatever [alwaysShows] says.
  Future<void> tellSpend(SpendLeft? left, {required bool hidden});

  /// Null when nobody is signed in; the same below, or when there is none yet.
  Future<void> tellStreak(StreakNow? streak);
  Future<void> tellNight(NightSlept? night);
  Future<void> tellWeight(LastWeight? weight);

  /// Whether the amount is always in sight, or only after a tap.
  Future<bool> alwaysShows();
  Future<void> setAlwaysShows({required bool on});

  /// What the last tap on a widget asked to open, once.
  Future<WidgetTarget?> takeOpened();

  /// Offers to put one on the home screen. False when the phone can't.
  Future<bool> add(HomeWidgetKind kind);
}
