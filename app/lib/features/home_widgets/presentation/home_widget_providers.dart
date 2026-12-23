import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/home_widgets/data/channel_home_widgets.dart';
import 'package:ordo/features/home_widgets/domain/home_widgets.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// Null where there are none.
final homeWidgetsProvider = Provider<HomeWidgets?>(
  (_) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const ChannelHomeWidgets()
      : null,
);

final widgetAlwaysShowsProvider = FutureProvider<bool>(
  (ref) async => await ref.watch(homeWidgetsProvider)?.alwaysShows() ?? false,
);

/// What a widget shows. Not `known` while it is loading, and nothing to show
/// once the user signs out.
typedef WidgetFact<T> = ({bool known, T? value});

/// Reads the fact of a widget for who is signed in. [read] gives null while
/// something is loading.
WidgetFact<T> _fact<T>(Ref ref, WidgetFact<T>? Function() read) {
  const unknown = (known: false, value: null);
  return switch (ref.watch(sessionStatusProvider)) {
    SessionStatus.signedOut => (known: true, value: null),
    SessionStatus.ready => read() ?? unknown,
    _ => unknown,
  };
}

/// Half of the movements would show too much money, so it waits for all.
final spendLeftProvider = Provider<WidgetFact<SpendLeft>>(
  (ref) => _fact(ref, () {
    final loaded =
        ref.watch(balancesReadyProvider) &&
        [
          ref.watch(categoriesProvider),
          ref.watch(budgetsProvider),
          ref.watch(recurringProvider),
          ref.watch(thisMonthMovementsProvider),
          ref.watch(lastMonthMovementsProvider),
        ].every((v) => v.hasValue);
    if (!loaded) return null;
    final room = ref.watch(cardRoomProvider);
    return (
      known: true,
      value: room == null
          ? null
          : (minor: room.left, payday: ref.watch(nextPaydayProvider)),
    );
  }),
);

final streakNowProvider = Provider<WidgetFact<StreakNow>>(
  (ref) => _fact(ref, () {
    final stats = ref.watch(userStatsProvider).value;
    if (stats == null) return null;
    return (
      known: true,
      value: (
        days: stats.currentStreak,
        last: stats.lastActivity,
        level: stats.progress,
      ),
    );
  }),
);

final nightSleptProvider = Provider<WidgetFact<NightSlept>>(
  (ref) => _fact(ref, () {
    final checkins = ref.watch(checkinsProvider).value;
    if (checkins == null) return null;
    NightSlept? last;
    for (final Checkin(:day, :sleepMinutes) in checkins) {
      if (sleepMinutes == null || (last?.day.isAfter(day) ?? false)) continue;
      last = (day: day, minutes: sleepMinutes);
    }
    return (known: true, value: last);
  }),
);

final lastWeightProvider = Provider<WidgetFact<LastWeight>>(
  (ref) => _fact(ref, () {
    final weights = ref.watch(weightsProvider).value;
    final settings = ref.watch(fitnessSettingsProvider).value;
    if (weights == null || settings == null) return null;
    final last = weights.lastOrNull;
    final target = settings.targetGrams;
    return (
      known: true,
      value: last == null
          ? null
          : (
              day: last.day,
              text: settings.unit.format(last.grams),
              target: target == null ? null : settings.unit.format(target),
            ),
    );
  }),
);

/// Keeps the widgets up to date with the app. Kept alive by the root widget.
/// The one of the water is told by its reminder.
final homeWidgetsUpdatesProvider = Provider<void>((ref) {
  final widgets = ref.watch(homeWidgetsProvider);
  if (widgets == null) return;
  final all = <Future<void> Function()>[];

  Future<void> Function() keep<T>(
    Provider<WidgetFact<T>> fact,
    Future<void> Function(T?) send,
  ) {
    Future<void> tell() async {
      final (:known, :value) = ref.read(fact);
      if (!known) return;
      try {
        await send(value);
      } on Exception catch (e) {
        // The app still shows it.
        debugPrint('Home widget: ${e.runtimeType}');
      }
    }

    ref.listen(fact, (_, _) => unawaited(tell()));
    all.add(tell);
    return tell;
  }

  final spend = keep(
    spendLeftProvider,
    (left) => widgets.tellSpend(left, hidden: ref.read(hideAmountsProvider)),
  );
  ref.listen(hideAmountsProvider, (_, _) => unawaited(spend()));
  keep(streakNowProvider, widgets.tellStreak);
  keep(nightSleptProvider, widgets.tellNight);
  keep(lastWeightProvider, widgets.tellWeight);

  void tellAll() {
    for (final tell in all) {
      unawaited(tell());
    }
  }

  tellAll();
  // The same figures, but of today.
  final lifecycle = AppLifecycleListener(onResume: tellAll);
  ref.onDispose(lifecycle.dispose);
});
