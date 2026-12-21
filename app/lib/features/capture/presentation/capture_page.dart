import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/core/config/env.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/capture/data/supabase_capture_alias_repository.dart';
import 'package:ordo/features/capture/domain/capture_alias.dart';

final captureAliasRepositoryProvider = Provider<CaptureAliasRepository>(
  (ref) => SupabaseCaptureAliasRepository(ref.watch(supabaseClientProvider)),
);

final captureAliasProvider = FutureProvider<String?>(
  (ref) => ref.watch(captureAliasRepositoryProvider).fetchAlias(),
);

/// Shows the user's capture address and how to forward bank emails to it.
class CapturePage extends ConsumerStatefulWidget {
  const CapturePage({super.key});

  @override
  ConsumerState<CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends ConsumerState<CapturePage> {
  final _formKey = GlobalKey<FormState>();
  final _alias = TextEditingController();
  bool _editing = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _alias.dispose();
    super.dispose();
  }

  Future<void> _claim() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(captureAliasRepositoryProvider).claim(_alias.text);
      ref.invalidate(captureAliasProvider);
      if (mounted) setState(() => _editing = false);
    } on CaptureAliasFailure catch (e) {
      if (mounted) {
        setState(
          () => _error = switch (e.reason) {
            CaptureAliasFailureReason.taken => 'Ese alias ya está en uso.',
            CaptureAliasFailureReason.invalid => 'Alias no válido.',
            CaptureAliasFailureReason.network =>
              'Necesitas conexión para guardar el alias.',
          },
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final alias = ref.watch(captureAliasProvider);
    final profile = ref.watch(profileProvider).value;

    return ShellPage(
      title: 'Captura automática',
      subtitle:
          'Reenvía los correos de tu banco y tus gastos aparecen solos en '
          '"Por revisar".',
      children: [
        ...alias.when(
          loading: () => [const Center(child: CircularProgressIndicator())],
          error: (_, _) => [
            const Text('No pudimos cargar tu alias. Revisa tu conexión.'),
            TextButton(
              onPressed: () => ref.invalidate(captureAliasProvider),
              child: const Text('Reintentar'),
            ),
          ],
          data: (value) {
            if (value == null || _editing) {
              if (_alias.text.isEmpty) {
                _alias.text =
                    value ?? CaptureAlias.suggest(profile?.displayName ?? '');
              }
              return [GlassCard(child: _aliasForm())];
            }
            return [
              _AddressCard(
                alias: value,
                onEdit: () => setState(() {
                  _alias.text = value;
                  _editing = true;
                }),
              ),
              const SizedBox(height: 16),
              const _Steps(),
            ];
          },
        ),
      ],
    );
  }

  Widget _aliasForm() => Form(
    key: _formKey,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Elige tu alias', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextFormField(
          key: const Key('capture.alias'),
          controller: _alias,
          decoration: const InputDecoration(labelText: 'Alias'),
          autocorrect: false,
          validator: CaptureAlias.validate,
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving ? null : _claim,
          child: const Text('Guardar alias'),
        ),
      ],
    ),
  );
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({required this.alias, required this.onEdit});

  final String alias;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final address = Env.captureInboxAddress.isEmpty
        ? null
        : CaptureAlias.address(Env.captureInboxAddress, alias);
    return GlassCard(
      tint: OrdoColors.indigoLight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardHeader(
            'Tu dirección de captura',
            icon: Icons.alternate_email,
          ),
          const SizedBox(height: 14),
          SelectableText(
            address ?? 'Alias: $alias (falta configurar la bandeja de Ordo)',
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            children: [
              if (address != null)
                FilledButton.icon(
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Copiar'),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: address));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Dirección copiada')),
                      );
                    }
                  },
                ),
              OutlinedButton(
                onPressed: onEdit,
                child: const Text('Cambiar alias'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const steps = [
      _step1,
      _step2,
      _step3,
      'Listo: cada compra llega a "Por revisar". Confírmala y gana 5 XP.',
    ];
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardHeader('Cómo activarlo', icon: Icons.route_outlined),
          const SizedBox(height: 16),
          for (final (i, s) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == steps.length - 1
                          ? OrdoColors.mint
                          : OrdoColors.indigo,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: sora(13, FontWeight.w700).copyWith(
                        color: i == steps.length - 1
                            ? OrdoColors.ink
                            : Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(s, style: theme.textTheme.bodyMedium),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

const _step1 =
    'En Gmail (en la web): Configuración > Reenvío y correo POP/IMAP > '
    'Agregar una dirección de reenvío, y pega tu dirección de Ordo.';
const _step2 =
    'Gmail enviará un código de confirmación a la bandeja de Ordo; '
    'quien la administra te lo pasa para terminar.';
const _step3 =
    'Crea un filtro con el remitente de tu banco (por ejemplo '
    'alertas@tubanco.hn) y elige "Reenviar a" tu dirección de Ordo.';
