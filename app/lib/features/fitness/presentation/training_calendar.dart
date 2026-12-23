import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/training_plan.dart';
import 'package:ordo/features/fitness/presentation/training_sheet.dart';

/// A month of the plan at a time: what was done, what was missed and what is
/// ahead. Touching a day selects it.
class TrainingCalendar extends StatefulWidget {
  const TrainingCalendar({
    required this.plan,
    required this.habit,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final TrainingPlan plan;
  final HabitProgress habit;
  final DateTime selected;
  final ValueChanged<DateTime> onSelected;

  @override
  State<TrainingCalendar> createState() => _TrainingCalendarState();
}

class _TrainingCalendarState extends State<TrainingCalendar> {
  late DateTime _month = _first(widget.selected);

  static DateTime _first(DateTime d) => DateTime(d.year, d.month);

  @override
  void didUpdateWidget(TrainingCalendar old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _month = _first(widget.selected);
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final habit = widget.habit;
    final theme = Theme.of(context).textTheme;
    final next = DateTime(_month.year, _month.month + 1);
    final previous = DateTime(_month.year, _month.month - 1);
    // What was done before the plan is there too.
    final from = habit.days.fold(
      plan.startsOn,
      (a, b) => b.isBefore(a) ? b : a,
    );
    final start = mondayOf(_month);
    final weeks = (daysBetween(start, next) / 7).ceil();
    final planned = plan.days
        .where((d) => !d.isBefore(_month) && d.isBefore(next))
        .length;
    return GlassCard(
      key: const Key('training.calendar'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                key: const Key('training.previous'),
                tooltip: 'Mes anterior',
                icon: const Icon(Icons.chevron_left),
                onPressed: _month.isAfter(from)
                    ? () => setState(() => _month = previous)
                    : null,
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      toBeginningOfSentenceCase(
                        DateFormat('MMMM y', 'es').format(_month),
                      ),
                      textAlign: TextAlign.center,
                      style: theme.titleMedium,
                    ),
                    Text(
                      '$planned ${planned == 1 ? 'día' : 'días'} de ejercicio',
                      textAlign: TextAlign.center,
                      style: theme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const Key('training.next'),
                tooltip: 'Mes siguiente',
                icon: const Icon(Icons.chevron_right),
                onPressed: next.isAfter(plan.endsOn)
                    ? null
                    : () => setState(() => _month = next),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: Row(
              children: [
                for (final l in weekdayLetters)
                  Expanded(
                    child: Text(
                      l,
                      textAlign: TextAlign.center,
                      style: theme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          for (var w = 0; w < weeks; w++)
            Row(
              children: [
                for (var d = 0; d < 7; d++)
                  Expanded(
                    child: () {
                      final day = addDays(start, w * 7 + d);
                      return day.month == _month.month
                          ? _Day(
                              day: day,
                              today: habit.today,
                              planned: plan.trainsOn(day),
                              done: habit.doneOn(day),
                              last: day == plan.endsOn,
                              selected: day == widget.selected,
                              onTap: () => widget.onSelected(day),
                            )
                          : const SizedBox(height: 46);
                    }(),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 16,
            runSpacing: 6,
            children: [
              _Legend('Hecho', fill: OrdoColors.accent),
              _Legend(
                'Por hacer',
                fill: OrdoColors.accent.withValues(alpha: 0.18),
              ),
              _Legend('Sin hacer', border: OrdoColors.textMuted),
              const _Legend('Meta', icon: Icons.flag),
            ],
          ),
        ],
      ),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({
    required this.day,
    required this.today,
    required this.planned,
    required this.done,
    required this.last,
    required this.selected,
    required this.onTap,
  });

  final DateTime day;
  final DateTime today;
  final bool planned;
  final bool done;
  final bool last;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final missed = planned && !done && day.isBefore(today);
    final state = done
        ? 'hecho'
        : missed
        ? 'sin hacer'
        : planned
        ? 'día de ejercicio'
        : 'descanso';
    final color = done
        ? Theme.of(context).colorScheme.onPrimary
        : planned && !missed
        ? OrdoColors.accent
        : OrdoColors.textMuted;
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${DateFormat("EEEE d 'de' MMMM", 'es').format(day)}, $state'
          '${last ? ', fecha de la meta' : ''}',
      child: InkWell(
        key: Key('training.on.${dayKey(day)}'),
        borderRadius: BorderRadius.circular(OrdoRadius.sm),
        onTap: onTap,
        child: SizedBox(
          height: 46,
          child: Center(
            child: Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              // The selected one has a ring around it.
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: selected
                    ? Border.all(color: OrdoColors.text, width: 2)
                    : null,
              ),
              child: Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done
                      ? OrdoColors.accent
                      : planned && !missed
                      ? OrdoColors.accent.withValues(alpha: 0.18)
                      : null,
                  border: missed
                      ? Border.all(color: OrdoColors.textMuted)
                      : null,
                ),
                child: ExcludeSemantics(
                  child: last && !done
                      ? Icon(Icons.flag, size: 16, color: OrdoColors.accent)
                      : FittedBox(
                          child: Text(
                            '${day.day}',
                            style: sora(
                              13,
                              day == today ? FontWeight.w800 : FontWeight.w500,
                            ).copyWith(color: color),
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
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, {this.fill, this.border, this.icon});

  final String label;
  final Color? fill;
  final Color? border;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null)
        Icon(icon, size: 14, color: OrdoColors.accent)
      else
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: fill,
            border: border == null ? null : Border.all(color: border!),
          ),
        ),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}
