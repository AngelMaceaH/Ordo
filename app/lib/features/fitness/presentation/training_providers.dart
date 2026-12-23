import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/training_plan.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

final trainingPlanProvider = StreamProvider<TrainingPlan?>(
  (ref) => ref.watch(fitnessRepositoryProvider).watchPlan(),
);

/// The habit that training marks. Null while loading, without a plan or when
/// the habit was removed.
final trainingHabitProvider = Provider<HabitProgress?>((ref) {
  final id = ref.watch(trainingPlanProvider).value?.habitId;
  return ref
      .watch(habitProgressProvider)
      .value
      ?.where((h) => h.habit.id == id)
      .firstOrNull;
});

const _key = 'ordo.workoutDone';

/// The exercises already done today, by id. On this device, until tomorrow.
final doneExercisesProvider = NotifierProvider<DoneExercises, Set<String>>(
  DoneExercises.new,
);

class DoneExercises extends Notifier<Set<String>> {
  late String _day;

  @override
  Set<String> build() {
    _day = dayKey(ref.watch(todayProvider));
    unawaited(_load(_day));
    return const {};
  }

  Future<void> _load(String day) async {
    try {
      final saved = (await SharedPreferences.getInstance()).getStringList(_key);
      if (!ref.mounted || day != _day || state.isNotEmpty) return;
      // The day goes first.
      if (saved != null && saved.firstOrNull == day) {
        state = saved.skip(1).toSet();
      }
    } on Exception {
      // Nothing saved: starts unchecked.
    }
  }

  Future<void> toggle(String id) async {
    state = state.contains(id) ? ({...state}..remove(id)) : {...state, id};
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, [_day, ...state]);
    } on Exception {
      // Keeps working until the app closes.
    }
  }
}
