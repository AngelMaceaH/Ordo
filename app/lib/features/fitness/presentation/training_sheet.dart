import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/app/ui/sheet.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/training_plan.dart';
import 'package:ordo/features/fitness/domain/weight.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/fitness/presentation/weight_sheet.dart';

/// Creates the routine, or changes [plan].
Future<void> showTrainingSheet(BuildContext context, {TrainingPlan? plan}) =>
    showOrdoSheet<void>(context, builder: (_) => _TrainingSheet(plan: plan));

class _TrainingSheet extends ConsumerStatefulWidget {
  const _TrainingSheet({this.plan});

  final TrainingPlan? plan;

  @override
  ConsumerState<_TrainingSheet> createState() => _TrainingSheetState();
}

class _TrainingSheetState extends ConsumerState<_TrainingSheet> {
  late TrainingGoal _goal = widget.plan?.goal ?? TrainingGoal.lose;
  late TrainingPlace _place = widget.plan?.place ?? TrainingPlace.home;
  late TrainingLevel _level = widget.plan?.level ?? TrainingLevel.beginner;
  late final Set<int> _days = {...?widget.plan?.weekdays};
  late int _minutes = widget.plan?.minutes ?? 30;
  late bool _lowImpact = widget.plan?.lowImpact ?? false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (_days.isEmpty) _days.addAll({1, 3, 5});
  }

  /// The habit it already marks, or the one about exercise.
  Habit? _habitIn(List<Habit> habits) =>
      habits.where((h) => h.id == widget.plan?.habitId).firstOrNull ??
      habits
          .where((h) => h.name.toLowerCase().contains('ejercicio'))
          .firstOrNull ??
      habits.where((h) => h.icon == 'fitness').firstOrNull;

  TrainingPlan _plan(String habitId, DateTime today, int weeks) => TrainingPlan(
    habitId: habitId,
    goal: _goal,
    place: _place,
    level: _level,
    weekdays: {..._days},
    minutes: _minutes,
    lowImpact: _lowImpact,
    startsOn: today,
    endsOn: addDays(today, weeks * 7 - 1),
    swaps: widget.plan?.swaps ?? const {},
  );

  Future<void> _save(TrainingPlan draft, List<Habit> habits) async {
    if (_saving) return;
    setState(() => _saving = true);
    final repo = ref.read(fitnessRepositoryProvider);
    final old = _habitIn(habits);
    final habit = Habit(
      id: old?.id ?? uuidV4(),
      name: old?.name ?? 'Ejercicio',
      icon: old?.icon ?? 'fitness',
      weeklyTarget: _days.length,
      dailyAmount: old?.dailyAmount ?? 1,
      unit: old?.unit ?? '',
      createdAt: old?.createdAt ?? DateTime.now(),
    );
    // First the habit: the plan points to it.
    if (old?.weeklyTarget != habit.weeklyTarget) await repo.saveHabit(habit);
    await repo.savePlan(
      _plan(
        habit.id,
        draft.startsOn,
        (daysBetween(draft.startsOn, draft.endsOn) + 1) ~/ 7,
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _remove(TrainingPlan plan) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Quitar tu rutina?'),
        content: const Text(
          'Se borra el calendario. Tu hábito y los días que ya hiciste se '
          'quedan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('training.remove.confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Quitar'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await ref.read(fitnessRepositoryProvider).removePlan(plan);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final today = ref.watch(todayProvider);
    final habits = ref.watch(habitsProvider).value;
    final weights = ref.watch(weightsProvider).value;
    final settings = ref.watch(fitnessSettingsProvider).value;
    final loaded = habits != null && weights != null && settings != null;
    final grams = weights?.lastOrNull?.grams;
    final target = settings?.targetGrams;
    final length = planLength(_goal, grams: grams, targetGrams: target);
    final plan = widget.plan;
    final draft = _plan('', today, length.weeks);
    final label = theme.titleSmall;

    return SheetBody(
      action: FilledButton(
        key: const Key('training.save'),
        onPressed: loaded && !_saving ? () => _save(draft, habits) : null,
        child: Text(plan == null ? 'Crear mi rutina' : 'Guardar'),
      ),
      children: [
        Text(
          plan == null ? 'Nueva rutina' : 'Cambiar rutina',
          style: theme.titleLarge,
        ),
        const SizedBox(height: OrdoSpace.sm),
        Text('¿Qué quieres lograr?', style: label),
        const SizedBox(height: 8),
        SegmentedTabs<TrainingGoal>(
          options: [for (final g in TrainingGoal.values) (g, g.label)],
          selected: _goal,
          onSelected: (g) => setState(() => _goal = g),
          maxWidth: double.infinity,
        ),
        const SizedBox(height: OrdoSpace.sm),
        Text('¿Qué días?', style: label),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var d = 1; d <= 7; d++)
              Expanded(
                child: _DayToggle(
                  day: d,
                  on: _days.contains(d),
                  // At least one, and one to rest.
                  onTap: _days.contains(d)
                      ? _days.length > 1
                            ? () => setState(() => _days.remove(d))
                            : null
                      : _days.length < TrainingPlan.maxDays
                      ? () => setState(() => _days.add(d))
                      : null,
                ),
              ),
          ],
        ),
        const SizedBox(height: OrdoSpace.sm),
        Text('¿Cuánto tiempo cada día?', style: label),
        const SizedBox(height: 8),
        SegmentedTabs<int>(
          options: [
            for (final m in const [20, 30, 45, 60]) (m, '$m min'),
          ],
          selected: _minutes,
          onSelected: (m) => setState(() => _minutes = m),
          maxWidth: double.infinity,
        ),
        const SizedBox(height: OrdoSpace.sm),
        Text('¿Con qué cuentas?', style: label),
        const SizedBox(height: 8),
        SegmentedTabs<TrainingPlace>(
          options: [for (final p in TrainingPlace.values) (p, p.label)],
          selected: _place,
          onSelected: (p) => setState(() => _place = p),
          maxWidth: double.infinity,
        ),
        const SizedBox(height: OrdoSpace.sm),
        Text('¿Cómo estás hoy?', style: label),
        const SizedBox(height: 8),
        SegmentedTabs<TrainingLevel>(
          options: [for (final l in TrainingLevel.values) (l, l.label)],
          selected: _level,
          onSelected: (l) => setState(() => _level = l),
          maxWidth: double.infinity,
        ),
        SwitchListTile(
          key: const Key('training.lowImpact'),
          contentPadding: EdgeInsets.zero,
          title: Text('Sin saltos ni trote', style: label),
          subtitle: const Text('Para cuidar las rodillas'),
          value: _lowImpact,
          onChanged: (v) => setState(() => _lowImpact = v),
        ),
        if (loaded) ...[
          Text(
            '${draft.days.length} días de ejercicio, hasta el '
            '${DateFormat("d 'de' MMMM 'de' y", 'es').format(draft.endsOn)}',
            key: const Key('training.length'),
            style: label?.copyWith(color: OrdoColors.accent),
          ),
          const SizedBox(height: 4),
          Text(
            _why(length.reaches, grams, target, settings.unit),
            style: theme.bodySmall,
          ),
          if (_goal == TrainingGoal.lose && (grams == null || target == null))
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('training.weight'),
                onPressed: () => grams == null
                    ? showWeightSheet(context)
                    : showWeightSettings(context),
                child: Text(
                  grams == null ? 'Registrar mi peso' : 'Poner mi peso meta',
                ),
              ),
            ),
        ],
        if (plan != null) ...[
          const SizedBox(height: 4),
          Text(
            'Al guardar, el calendario empieza de nuevo hoy. Lo que ya hiciste '
            'se queda.',
            style: theme.bodySmall,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('training.remove'),
              onPressed: () => _remove(plan),
              child: const Text('Quitar rutina'),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          'Es una guía general. Si tienes una lesión o una condición médica, '
          'consulta antes a un médico, y detente si sientes dolor.',
          style: theme.bodySmall,
        ),
        const SizedBox(height: OrdoSpace.xs),
      ],
    );
  }

  /// Where the end of the calendar comes from.
  String _why(bool reaches, int? grams, int? target, WeightUnit unit) {
    if (_goal != TrainingGoal.lose) return 'Son 12 semanas para ver el cambio.';
    if (grams == null || target == null) {
      return 'Son 12 semanas. Con tu peso y tu peso meta calculo cuándo '
          'puedes llegar.';
    }
    if (target >= grams) return 'Ya estás en tu peso meta: son 12 semanas.';
    final pace = 'unas ${unit.format(weeklyLoss(grams))} por semana';
    return reaches
        ? 'Es una estimación, bajando $pace. También depende de cómo comes y '
              'duermes.'
        : 'Bajando $pace, tu meta toma más de un año. Este es el primero.';
  }
}

/// Monday to Sunday, for a narrow space.
const weekdayLetters = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
const weekdayNames = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

class _DayToggle extends StatelessWidget {
  const _DayToggle({required this.day, required this.on, required this.onTap});

  final int day;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 2),
    child: Semantics(
      button: true,
      selected: on,
      label: weekdayNames[day - 1],
      child: Material(
        color: on ? OrdoColors.accent : OrdoColors.glass,
        borderRadius: BorderRadius.circular(OrdoRadius.sm),
        child: InkWell(
          key: Key('training.day.$day'),
          borderRadius: BorderRadius.circular(OrdoRadius.sm),
          onTap: onTap,
          child: SizedBox(
            height: 44,
            child: Center(
              child: ExcludeSemantics(
                child: Text(
                  weekdayLetters[day - 1],
                  style: sora(14, FontWeight.w600).copyWith(
                    color: on
                        ? Theme.of(context).colorScheme.onPrimary
                        : OrdoColors.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
