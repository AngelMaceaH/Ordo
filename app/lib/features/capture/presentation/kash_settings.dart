import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/capture/data/supabase_kash_handles_repository.dart';
import 'package:ordo/features/capture/domain/kash_handles.dart';

final kashHandlesRepositoryProvider = Provider<KashHandlesRepository>(
  (ref) => SupabaseKashHandlesRepository(ref.watch(supabaseClientProvider)),
);

final kashHandlesProvider = FutureProvider<List<String>>(
  (ref) => ref.watch(kashHandlesRepositoryProvider).fetch(),
);

/// Kash moves money between banks; it holds no money, so it is not an
/// account. The user's own Kash users tell own-account moves from payments.
class KashSettings extends ConsumerWidget {
  const KashSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handles = ref.watch(kashHandlesProvider);
    final value = handles.value ?? const <String>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          onTap: handles.isLoading
              ? null
              : () => unawaited(_edit(context, ref, value)),
          child: ListTile(
            leading: IconTile(Icons.swap_horiz, color: OrdoColors.mint),
            title: Text(
              handles.isLoading
                  ? 'Cargando…'
                  : value.isEmpty
                  ? 'Agrega tu usuario de Kash'
                  : 'Kash: ${KashHandles.format(value)}',
            ),
            subtitle: const Text(
              'Lo que envíes a estos usuarios es un movimiento entre tus '
              'cuentas y no cuenta como gasto. A otras personas, sí.',
            ),
            trailing: Icon(
              Icons.chevron_right,
              color: OrdoColors.textFaint,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    List<String> current,
  ) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _KashHandlesDialog(initial: current),
    );
    if (saved ?? false) ref.invalidate(kashHandlesProvider);
  }
}

class _KashHandlesDialog extends ConsumerStatefulWidget {
  const _KashHandlesDialog({required this.initial});

  final List<String> initial;

  @override
  ConsumerState<_KashHandlesDialog> createState() => _KashHandlesDialogState();
}

class _KashHandlesDialogState extends ConsumerState<_KashHandlesDialog> {
  late final _text = TextEditingController(
    text: KashHandles.format(widget.initial),
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final handles = KashHandles.parse(_text.text);
    if (handles == null) {
      setState(() => _error = 'Usuarios como #amacea2, separados por coma');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(kashHandlesRepositoryProvider).save(handles);
      if (mounted) Navigator.of(context).pop(true);
    } on KashHandlesFailure {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Necesitas conexión para guardar.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Tus usuarios de Kash'),
    content: TextField(
      key: const Key('kash.handles'),
      controller: _text,
      autofocus: true,
      decoration: InputDecoration(
        hintText: '#amacea2',
        helperText: 'Solo los tuyos, no los de otras personas.',
        helperMaxLines: 2,
        errorText: _error,
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.of(context).pop(false),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: const Text('Guardar'),
      ),
    ],
  );
}
