import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/sheet.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/planning/presentation/budget_page.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/rewards/domain/reward.dart';

/// Creates a reward, or edits [reward].
Future<void> showRewardSheet(BuildContext context, {Reward? reward}) =>
    showOrdoSheet<void>(context, builder: (_) => _RewardSheet(reward: reward));

const List<({String name, String icon, int cost})> _ideas = [
  (name: 'Café con postre', icon: 'coffee', cost: 150),
  (name: 'Noche de cine', icon: 'movie', cost: 300),
  (name: 'Un gusto para mí', icon: 'redeem', cost: 800),
];

class _RewardSheet extends ConsumerStatefulWidget {
  const _RewardSheet({this.reward});

  final Reward? reward;

  @override
  ConsumerState<_RewardSheet> createState() => _RewardSheetState();
}

class _RewardSheetState extends ConsumerState<_RewardSheet> {
  late final _name = TextEditingController(text: widget.reward?.name);
  late final _cost = TextEditingController(
    text: widget.reward?.cost.toString(),
  );
  late String _icon = widget.reward?.icon ?? rewardIcons.first;
  String? _nameError;
  String? _costError;

  @override
  void dispose() {
    _name.dispose();
    _cost.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final cost = int.tryParse(_cost.text) ?? 0;
    setState(() {
      _nameError = name.isEmpty ? 'Ponle un nombre' : null;
      _costError = cost < 1 || cost > Reward.maxCost
          ? 'Escribe cuánto XP cuesta'
          : null;
    });
    if (_nameError != null || _costError != null) return;
    await ref
        .read(rewardsRepositoryProvider)
        .save(
          Reward(
            id: widget.reward?.id ?? uuidV4(),
            name: name,
            icon: _icon,
            cost: cost,
          ),
        );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _remove(Reward reward) async {
    await ref.read(rewardsRepositoryProvider).remove(reward);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final reward = widget.reward;
    return SheetBody(
      action: FilledButton(
        key: const Key('reward.save'),
        onPressed: _save,
        child: const Text('Guardar'),
      ),
      children: [
        Text(
          reward == null ? 'Nueva recompensa' : 'Editar recompensa',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: OrdoSpace.sm),
        TextField(
          key: const Key('reward.name'),
          controller: _name,
          autofocus: reward == null,
          maxLength: Reward.maxName,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            counterText: '',
            labelText: 'Qué te vas a dar',
            errorText: _nameError,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('reward.cost'),
          controller: _cost,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(7),
          ],
          onSubmitted: (_) => unawaited(_save()),
          decoration: InputDecoration(
            labelText: 'Cuánto cuesta',
            suffixText: 'XP',
            errorText: _costError,
          ),
        ),
        if (reward == null) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final idea in _ideas)
                ActionChip(
                  avatar: Icon(categoryIcon(idea.icon), size: 16),
                  label: Text(idea.name),
                  onPressed: () => setState(() {
                    _name.text = idea.name;
                    _cost.text = '${idea.cost}';
                    _icon = idea.icon;
                  }),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        IconPicker(
          icons: rewardIcons,
          value: _icon,
          onChanged: (i) => setState(() => _icon = i),
        ),
        if (reward != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('reward.remove'),
              onPressed: () => _remove(reward),
              child: const Text('Borrar recompensa'),
            ),
          ),
        const SizedBox(height: OrdoSpace.xs),
      ],
    );
  }
}
