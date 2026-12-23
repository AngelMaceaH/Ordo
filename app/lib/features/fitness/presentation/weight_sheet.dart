import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/app/ui/sheet.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/weight.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';

/// Writes down today's weight, or corrects [entry].
Future<void> showWeightSheet(BuildContext context, {WeightEntry? entry}) =>
    showOrdoSheet<void>(context, builder: (_) => _WeightSheet(entry: entry));

/// Unit and target.
Future<void> showWeightSettings(BuildContext context) =>
    showOrdoSheet<void>(context, builder: (_) => const _SettingsSheet());

class _WeightSheet extends ConsumerStatefulWidget {
  const _WeightSheet({this.entry});

  final WeightEntry? entry;

  @override
  ConsumerState<_WeightSheet> createState() => _WeightSheetState();
}

class _WeightSheetState extends ConsumerState<_WeightSheet> {
  final _field = TextEditingController();
  WeightUnit? _unit;
  String? _error;

  /// Opens with the last weight, selected so that writing replaces it.
  void _fill(WeightUnit unit, WeightEntry? last) {
    if (_unit != null) return;
    _unit = unit;
    if (last == null) return;
    final text = unit.number(last.grams);
    _field.value = TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: 0, extentOffset: text.length),
    );
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final unit = _unit ?? WeightUnit.lb;
    final grams = unit.parse(_field.text);
    if (grams == null) {
      setState(() => _error = 'Escribe tu peso en ${unit.code}');
      return;
    }
    final today = ref.read(todayProvider);
    final day = widget.entry?.day ?? today;
    await ref
        .read(fitnessRepositoryProvider)
        .saveWeight(WeightEntry(day: day, grams: grams));
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _remove(WeightEntry entry) async {
    await ref.read(fitnessRepositoryProvider).removeWeight(entry);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(fitnessSettingsProvider);
    final weights = ref.watch(weightsProvider);
    final entry = widget.entry;
    if (settings.hasValue && weights.hasValue) {
      _fill(
        settings.requireValue.unit,
        entry ?? weights.requireValue.lastOrNull,
      );
    }
    final today = ref.watch(todayProvider);
    final day = entry?.day ?? today;
    final theme = Theme.of(context).textTheme;
    return SheetBody(
      action: FilledButton(
        key: const Key('weight.save'),
        onPressed: _save,
        child: const Text('Guardar'),
      ),
      children: [
        Text(
          entry == null ? 'Registrar peso' : 'Corregir peso',
          style: theme.titleLarge,
        ),
        Text(
          day == today
              ? 'Hoy'
              : DateFormat("d 'de' MMMM 'de' y", 'es').format(day),
          style: theme.bodySmall,
        ),
        const SizedBox(height: OrdoSpace.sm),
        TextField(
          key: const Key('weight.field'),
          controller: _field,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => unawaited(_save()),
          style: sora(24, FontWeight.w600),
          decoration: InputDecoration(
            labelText: 'Peso',
            suffixText: (_unit ?? WeightUnit.lb).code,
            errorText: _error,
          ),
        ),
        if (entry != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('weight.remove'),
              onPressed: () => _remove(entry),
              child: const Text('Borrar este registro'),
            ),
          ),
        const SizedBox(height: OrdoSpace.xs),
      ],
    );
  }
}

class _SettingsSheet extends ConsumerStatefulWidget {
  const _SettingsSheet();

  @override
  ConsumerState<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends ConsumerState<_SettingsSheet> {
  late final FitnessSettings _before =
      ref.read(fitnessSettingsProvider).value ?? const FitnessSettings();
  late WeightUnit _unit = _before.unit;
  late final _target = TextEditingController(
    text: switch (_before.targetGrams) {
      final grams? => _unit.number(grams),
      null => '',
    },
  );
  String? _error;

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  /// What was written keeps its weight in the other unit.
  void _change(WeightUnit unit) => setState(() {
    final grams = _unit.parse(_target.text);
    _unit = unit;
    if (grams != null) _target.text = unit.number(grams);
  });

  Future<void> _save() async {
    final grams = _unit.parse(_target.text);
    if (grams == null && _target.text.trim().isNotEmpty) {
      setState(() => _error = 'Escribe un peso en ${_unit.code}');
      return;
    }
    await ref
        .read(fitnessRepositoryProvider)
        .saveSettings(FitnessSettings(unit: _unit, targetGrams: grams));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => SheetBody(
    action: FilledButton(
      key: const Key('weightSettings.save'),
      onPressed: _save,
      child: const Text('Guardar'),
    ),
    children: [
      Text('Unidad y meta', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: OrdoSpace.sm),
      SegmentedTabs<WeightUnit>(
        options: [for (final u in WeightUnit.values) (u, u.label)],
        selected: _unit,
        onSelected: _change,
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('weightSettings.target'),
        controller: _target,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'Peso meta (opcional)',
          suffixText: _unit.code,
          errorText: _error,
        ),
      ),
      const SizedBox(height: OrdoSpace.xs),
    ],
  );
}

/// "hoy", "ayer" or "15 dic".
String shortDay(DateTime day, DateTime today) =>
    switch (daysBetween(day, today)) {
      0 => 'hoy',
      1 => 'ayer',
      _ => DateFormat(
        day.year == today.year ? 'd MMM' : 'd MMM y',
        'es',
      ).format(day),
    };
