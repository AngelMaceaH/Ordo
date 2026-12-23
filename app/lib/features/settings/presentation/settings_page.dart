import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/app/shell.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/alerts/presentation/alert_providers.dart';
import 'package:ordo/features/alerts/presentation/alert_settings.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/capture/presentation/capture_settings.dart';
import 'package:ordo/features/capture/presentation/kash_settings.dart';
import 'package:ordo/features/capture/presentation/notification_providers.dart';
import 'package:ordo/features/capture/presentation/notification_settings.dart';
import 'package:ordo/features/gamification/presentation/level_avatar.dart';
import 'package:ordo/features/home_widgets/presentation/home_widget_providers.dart';
import 'package:ordo/features/home_widgets/presentation/home_widget_settings.dart';
import 'package:ordo/features/lock/presentation/lock_providers.dart';
import 'package:ordo/features/lock/presentation/lock_settings.dart';
import 'package:ordo/features/updates/presentation/update_providers.dart';
import 'package:ordo/features/updates/presentation/update_settings.dart';

/// The app's settings in one place: profile, automatic capture, Kash users
/// and sync.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Only Android lets an app read other apps' notifications.
    final notifications = ref.watch(deviceNotificationsProvider) != null;
    final alerts = ref.watch(systemAlertsProvider) != null;
    final lock = ref.watch(deviceAuthProvider) != null;
    final updates = ref.watch(updateInstallerProvider) != null;
    final widgets = ref.watch(homeWidgetsProvider) != null;
    return ShellPage(
      title: 'Configuración',
      children: [
        ResponsiveColumns(
          minWidth: 480,
          weights: [
            3.4,
            1.6,
            if (lock) 1.6,
            if (widgets) 5.2,
            if (alerts) 2.8,
            if (notifications) 5,
            6,
            1.6,
            1.6,
            if (hasShortcuts) 2.4,
            if (updates) 1.6,
          ],
          items: [
            const _Section(
              title: 'Perfil',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ProfileCard(),
                  SizedBox(height: 12),
                  LevelCard(),
                ],
              ),
            ),
            const _Section(
              title: 'Apariencia',
              description:
                  'En automático, Ordo usa el modo claro de 6:00 a. m. a '
                  '6:00 p. m. y el oscuro el resto del día.',
              child: _AppearanceCard(),
            ),
            if (lock)
              const _Section(
                title: 'Seguridad',
                description:
                    'Ordo se bloquea cada vez que sales de la app. Tus compras '
                    'del banco se siguen leyendo.',
                child: LockSettings(),
              ),
            if (widgets)
              const _Section(
                title: 'Widgets',
                description:
                    'Ordo en la pantalla de inicio de tu teléfono. Lo que '
                    'puedes gastar sale oculto; toca el ojo del widget para '
                    'verlo por unos segundos.',
                child: HomeWidgetSettings(),
              ),
            if (alerts)
              const _Section(
                title: 'Avisos en Windows',
                description:
                    'Ordo te avisa cuando entra un movimiento por revisar. '
                    'Con la ventana cerrada sigue junto al reloj; para '
                    'cerrarlo del todo, clic derecho en su ícono y Salir.',
                child: AlertSettings(),
              ),
            if (notifications)
              const _Section(
                title: 'Notificaciones del banco',
                description:
                    'Ordo lee solo las apps que elijas aquí. Lo demás que '
                    'llega a tu teléfono se ignora sin guardarlo ni enviarlo.',
                child: NotificationSettings(),
              ),
            const _Section(
              title: 'Captura por correo',
              description:
                  'Reenvía los correos de tu banco y tus gastos aparecen solos '
                  'en "Por revisar".',
              child: CaptureSettings(),
            ),
            const _Section(
              title: 'Kash',
              child: KashSettings(),
            ),
            const _Section(
              title: 'Sincronización',
              child: _SyncCard(),
            ),
            if (hasShortcuts)
              _Section(
                title: 'Atajos de teclado',
                child: GlassCard(
                  child: RowGroup(
                    children: [
                      for (final (keys, what) in keyboardShortcuts)
                        ListRow(title: what, trailing: Text(keys)),
                    ],
                  ),
                ),
              ),
            if (updates)
              const _Section(title: 'Versión', child: UpdateSettings()),
          ],
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.child,
    this.description,
  });

  final String title;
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
          child: CardHeader(title),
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
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const SyncStatusChip(),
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
        child: SegmentedTabs<Appearance>(
          key: const Key('appearance'),
          options: [for (final a in Appearance.values) (a, a.label)],
          selected: mode,
          onSelected: ref.read(appearanceProvider.notifier).set,
        ),
      ),
    );
  }
}
