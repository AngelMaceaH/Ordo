import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/app/ui/sheet.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/planning/presentation/budget_page.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// Creates a habit, with [icon] already chosen, or edits [habit].
Future<void> showHabitSheet(
  BuildContext context, {
  Habit? habit,
  String? icon,
}) => showOrdoSheet<void>(
  context,
  builder: (_) => _HabitSheet(habit: habit, icon: icon),
);

class _HabitSheet extends ConsumerStatefulWidget {
  const _HabitSheet({this.habit, this.icon});

  final Habit? habit;
  final String? icon;

  @override
  ConsumerState<_HabitSheet> createState() => _HabitSheetState();
}

class _HabitSheetState extends ConsumerState<_HabitSheet> {
  late final _name = TextEditingController(text: widget.habit?.name);
  late String _icon = widget.habit?.icon ?? widget.icon ?? habitIcons.first;
  late int _target = widget.habit?.weeklyTarget ?? 3;
  late bool _counted = widget.habit?.counted ?? false;
  late final _amount = TextEditingController(
    text: (widget.habit?.counted ?? false)
        ? '${widget.habit!.dailyAmount}'
        : null,
  );
  late final _unit = TextEditingController(text: widget.habit?.unit);
  String? _error;
  String? _amountError;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _unit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final amount = _counted ? int.tryParse(_amount.text) ?? 0 : 1;
    setState(() {
      _error = name.isEmpty ? 'Ponle un nombre' : null;
      _amountError = _counted && (amount < 2 || amount > Habit.maxAmount)
          ? 'Más de 1'
          : null;
    });
    if (_error != null || _amountError != null) return;
    await ref
        .read(fitnessRepositoryProvider)
        .saveHabit(
          Habit(
            id: widget.habit?.id ?? uuidV4(),
            name: name,
            icon: _icon,
            weeklyTarget: _target,
            dailyAmount: amount,
            unit: _counted ? _unit.text.trim() : '',
            createdAt: widget.habit?.createdAt ?? DateTime.now(),
          ),
        );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _remove(Habit habit) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('¿Borrar "${habit.name}"?'),
        content: const Text(
          'Ya no verás sus días marcados. El XP que ganaste se queda.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('habit.remove.confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await ref.read(fitnessRepositoryProvider).removeHabit(habit);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final habit = widget.habit;
    final theme = Theme.of(context).textTheme;
    return SheetBody(
      action: FilledButton(
        key: const Key('habit.save'),
        onPressed: _save,
        child: const Text('Guardar'),
      ),
      children: [
        Text(
          habit == null ? 'Nuevo hábito' : 'Editar hábito',
          style: theme.titleLarge,
        ),
        const SizedBox(height: OrdoSpace.sm),
        TextField(
          key: const Key('habit.name'),
          controller: _name,
          autofocus: habit == null,
          maxLength: Habit.maxName,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            counterText: '',
            labelText: 'Nombre (ej. Caminar)',
            errorText: _error,
          ),
        ),
        const SizedBox(height: 12),
        SegmentedTabs<bool>(
          options: const [(false, 'Solo marcar'), (true, 'Por cantidad')],
          selected: _counted,
          onSelected: (c) => setState(() => _counted = c),
        ),
        if (_counted) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('habit.amount'),
                  controller: _amount,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  decoration: InputDecoration(
                    labelText: 'Meta al día',
                    errorText: _amountError,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  key: const Key('habit.unit'),
                  controller: _unit,
                  maxLength: Habit.maxUnit,
                  decoration: const InputDecoration(
                    counterText: '',
                    labelText: 'De qué',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final u in const ['vasos', 'minutos', 'páginas', 'pasos'])
                ActionChip(
                  label: Text(u),
                  onPressed: () => setState(() => _unit.text = u),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                _target == 7
                    ? 'Todos los días'
                    : '$_target ${_target == 1 ? 'día' : 'días'} por semana',
                style: theme.titleSmall,
              ),
            ),
            IconButton(
              key: const Key('habit.less'),
              tooltip: 'Menos días',
              onPressed: _target > 1 ? () => setState(() => _target--) : null,
              icon: const Icon(Icons.remove_circle_outline),
            ),
            IconButton(
              key: const Key('habit.more'),
              tooltip: 'Más días',
              onPressed: _target < 7 ? () => setState(() => _target++) : null,
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
        const SizedBox(height: 12),
        IconPicker(
          icons: habitIcons,
          value: _icon,
          onChanged: (i) => setState(() => _icon = i),
        ),
        if (habit != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('habit.remove'),
              onPressed: () => _remove(habit),
              child: const Text('Borrar hábito'),
            ),
          ),
        const SizedBox(height: OrdoSpace.xs),
      ],
    );
  }
}
