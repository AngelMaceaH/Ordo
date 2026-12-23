import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/life/domain/life_goal.dart';

final _goalsProvider = StreamProvider<List<LifeGoal>>(
  (ref) => ref.watch(lifeRepositoryProvider).watchGoals(),
);

final _stepsProvider = StreamProvider<List<GoalStep>>(
  (ref) => ref.watch(lifeRepositoryProvider).watchSteps(),
);

/// Every goal with its steps, the ones with the soonest date first.
final goalPlansProvider = Provider<AsyncValue<List<GoalPlan>>>((ref) {
  final goals = ref.watch(_goalsProvider);
  final steps = ref.watch(_stepsProvider).value;
  if (goals.hasError) {
    return AsyncError(goals.error!, goals.stackTrace ?? StackTrace.empty);
  }
  if (!goals.hasValue || steps == null) return const AsyncLoading();
  final far = DateTime(9999);
  return AsyncData(
    [for (final g in goals.requireValue) GoalPlan.of(g, steps)]..sort((a, b) {
      final target = (a.goal.targetOn ?? far).compareTo(b.goal.targetOn ?? far);
      return target != 0
          ? target
          : (a.goal.createdAt ?? far).compareTo(b.goal.createdAt ?? far);
    }),
  );
});

/// Tries again after an error.
void retryGoals(WidgetRef ref) => ref
  ..invalidate(_goalsProvider)
  ..invalidate(_stepsProvider);

final stepSoonProvider = Provider<GoalStep?>(
  (ref) => stepSoon(
    ref.watch(goalPlansProvider).value ?? const [],
    ref.watch(todayProvider),
  ),
);
