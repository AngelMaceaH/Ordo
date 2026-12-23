import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/features/updates/presentation/update_prompt.dart';
import 'package:ordo/features/updates/presentation/update_providers.dart';

/// The installed version, and looking for a new one by hand.
class UpdateSettings extends ConsumerStatefulWidget {
  const UpdateSettings({super.key});

  @override
  ConsumerState<UpdateSettings> createState() => _UpdateSettingsState();
}

class _UpdateSettingsState extends ConsumerState<UpdateSettings> {
  bool _checking = false;

  Future<void> _check() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _checking = true);
    final ok = await ref.read(updateProvider.notifier).check();
    if (!mounted) return;
    setState(() => _checking = false);
    if (ok && ref.read(updateProvider).release != null) {
      await showUpdateDialog(context);
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Ya tienes la última versión.'
              : 'No pudimos buscarla. Revisa tu conexión.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(updateProvider);
    final installed = status.installed;
    final release = status.release;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(installed == null ? 'Ordo' : 'Ordo ${installed.name}'),
          if (release != null)
            Text(
              'Disponible: ${release.name}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('update.check'),
            onPressed: _checking ? null : () => unawaited(_check()),
            icon: const Icon(Icons.system_update_outlined, size: 18),
            label: Text(
              _checking
                  ? 'Buscando…'
                  : release == null
                  ? 'Buscar actualización'
                  : 'Actualizar',
            ),
          ),
        ],
      ),
    );
  }
}
