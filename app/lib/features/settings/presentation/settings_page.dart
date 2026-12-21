import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/app/shell.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/capture/presentation/capture_settings.dart';
import 'package:ordo/features/capture/presentation/kash_settings.dart';

/// The app's settings in one place: profile, automatic capture, Kash users
/// and sync.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) => ShellPage(
    title: 'Configuración',
    subtitle: 'Tu cuenta y cómo funciona Ordo, en un solo lugar.',
    children: [
      ResponsiveColumns(
        minWidth: 480,
        weights: const [2.2, 1.6, 6, 1.6, 1.6],
        items: const [
          _Section(
            title: 'Perfil',
            icon: Icons.person_outline,
            child: _ProfileCard(),
          ),
          _Section(
            title: 'Apariencia',
            icon: Icons.contrast,
            description:
                'En automático, Ordo usa el modo claro de 6:00 a. m. a '
                '6:00 p. m. y el oscuro el resto del día.',
            child: _AppearanceCard(),
          ),
          _Section(
            title: 'Captura automática',
            icon: Icons.forward_to_inbox_outlined,
            description:
                'Reenvía los correos de tu banco y tus gastos aparecen solos '
                'en "Por revisar".',
            child: CaptureSettings(),
          ),
          _Section(
            title: 'Kash',
            icon: Icons.swap_horiz,
            child: KashSettings(),
          ),
          _Section(
            title: 'Sincronización',
            icon: Icons.cloud_sync_outlined,
            child: _SyncCard(),
          ),
        ],
      ),
    ],
  );
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.icon,
    required this.child,
    this.description,
  });

  final String title;
  final IconData icon;
  final String? description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            children: [
              Icon(icon, size: 18, color: OrdoColors.mint),
              const SizedBox(width: 8),
              Text(title, style: theme.textTheme.titleMedium),
            ],
          ),
        ),
        if (description != null)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 12),
            child: Text(
              description!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: OrdoColors.textMuted,
              ),
            ),
          ),
        child,
      ],
    );
  }
}

class _ProfileCard extends ConsumerWidget {
  const _ProfileCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    final email = ref.watch(authUserProvider).value?.email;
    final name = profile?.displayName ?? '';
    final currency = profile?.defaultCurrency;
    final small = Theme.of(context).textTheme.bodySmall;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: OrdoColors.indigo,
                child: Text(
                  name.isEmpty ? '·' : name.characters.first.toUpperCase(),
                  style: sora(
                    18,
                    FontWeight.w700,
                  ).copyWith(color: Colors.white),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? 'Sin nombre' : name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (email != null)
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: small,
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (currency != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: Text('Moneda principal', style: small)),
                Text(
                  '${currency.code} (${currency.symbol})',
                  style: sora(13, FontWeight.w600),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('settings.signOut'),
              onPressed: () => ref.read(authRepositoryProvider).signOut(),
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Cerrar sesión'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncCard extends ConsumerWidget {
  const _SyncCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) => GlassCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tus movimientos se guardan en este dispositivo y se sincronizan '
          'con la nube cuando hay conexión.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const SyncStatusChip(),
            const Spacer(),
            TextButton.icon(
              key: const Key('settings.syncNow'),
              onPressed: () => ref.read(syncControllerProvider).syncNow(),
              icon: const Icon(Icons.sync, size: 18),
              label: const Text('Sincronizar ahora'),
            ),
          ],
        ),
      ],
    ),
  );
}

class _AppearanceCard extends ConsumerWidget {
  const _AppearanceCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appearanceProvider);
    return GlassCard(
      child: SizedBox(
        width: double.infinity,
        child: SegmentedButton<Appearance>(
          key: const Key('appearance'),
          showSelectedIcon: false,
          segments: [
            for (final a in Appearance.values)
              ButtonSegment(
                value: a,
                icon: Icon(a.icon, size: 18),
                label: Text(a.label),
              ),
          ],
          selected: {mode},
          onSelectionChanged: (s) =>
              ref.read(appearanceProvider.notifier).set(s.first),
        ),
      ),
    );
  }
}
