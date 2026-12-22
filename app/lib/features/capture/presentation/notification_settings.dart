import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/capture/domain/device_notifications.dart';
import 'package:ordo/features/capture/presentation/notification_providers.dart';

final notificationStatusProvider = FutureProvider<NotificationStatus?>(
  (ref) async => ref
      .watch(deviceNotificationsProvider)
      ?.status(ref.watch(currentUserIdProvider)),
);

final installedAppsProvider = FutureProvider<List<InstalledApp>>((ref) async {
  final apps =
      await ref.watch(deviceNotificationsProvider)?.installedApps() ??
      const <InstalledApp>[];
  return [...apps]
    ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
});

final sentNotificationsProvider = FutureProvider<List<SentNotification>>(
  (ref) => ref.watch(notificationInboxProvider).recent(),
);

/// Android only: permission, which app is each bank's, and what was read.
class NotificationSettings extends ConsumerStatefulWidget {
  const NotificationSettings({super.key});

  @override
  ConsumerState<NotificationSettings> createState() =>
      _NotificationSettingsState();
}

class _NotificationSettingsState extends ConsumerState<NotificationSettings> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // The permission is granted in Android's settings: look again on return.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(notificationStatusProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _choose(NotificationStatus status, String bank) async {
    final current = status.apps.entries
        .where((e) => e.value == bank)
        .firstOrNull
        ?.key;
    final choice = await showDialog<_AppChoice>(
      context: context,
      builder: (_) => _AppPicker(bank: bank, current: current),
    );
    if (choice == null || !mounted) return;
    final apps = {...status.apps}..removeWhere((_, b) => b == bank);
    if (choice.app case final app?) apps[app] = bank;
    await ref
        .read(deviceNotificationsProvider)
        ?.setApps(ref.read(currentUserIdProvider), apps);
    // Gets the key for sending with the app closed.
    unawaited(ref.read(notificationUploaderProvider)?.upload());
    ref.invalidate(notificationStatusProvider);
  }

  @override
  Widget build(BuildContext context) {
    final device = ref.watch(deviceNotificationsProvider);
    final status = ref.watch(notificationStatusProvider);
    final labels = {
      for (final a
          in ref.watch(installedAppsProvider).value ?? <InstalledApp>[])
        a.id: a.label,
    };
    return switch (status) {
      AsyncData(value: final s?) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Column(
              children: [
                _StepTile(
                  key: const Key('notifications.access'),
                  done: s.access,
                  title: 'Acceso a notificaciones',
                  subtitle: s.access
                      ? 'Activado'
                      : 'Activa "Ordo" en la lista. Si Android dice que es un '
                            'ajuste restringido: Información de la app > ⋮ > '
                            'Permitir ajustes restringidos, y vuelve aquí.',
                  onTap: () => unawaited(device?.openAccessSettings()),
                ),
                _StepTile(
                  key: const Key('notifications.battery'),
                  done: s.unrestrictedBattery,
                  title: 'Batería sin restricciones',
                  subtitle: s.unrestrictedBattery
                      ? 'Activado'
                      : 'Para que Samsung no detenga a Ordo: Batería > Sin '
                            'restricciones.',
                  onTap: () => unawaited(device?.openAppSettings()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GlassCard(
            padding: const EdgeInsets.fromLTRB(8, 18, 8, 10),
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: CardHeader('Tus apps', icon: Icons.apps),
                ),
                const SizedBox(height: 6),
                for (final bank in notificationInstitutions)
                  _bankTile(s, bank, labels),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const _RecentCard(),
        ],
      ),
      AsyncError() => const GlassCard(
        child: Text('No pudimos leer el estado de las notificaciones.'),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  Widget _bankTile(
    NotificationStatus s,
    String bank,
    Map<String, String> labels,
  ) {
    final app = s.apps.entries.where((e) => e.value == bank).firstOrNull?.key;
    return ListTile(
      key: Key('notifications.app.$bank'),
      title: Text(bank),
      subtitle: Text(app == null ? 'Sin app elegida' : labels[app] ?? app),
      trailing: Icon(
        app == null ? Icons.add : Icons.check_circle,
        color: app == null ? OrdoColors.textFaint : OrdoColors.mint,
      ),
      onTap: () => unawaited(_choose(s, bank)),
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.done,
    required this.title,
    required this.subtitle,
    required this.onTap,
    super.key,
  });

  final bool done;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(
      done ? Icons.check_circle : Icons.radio_button_unchecked,
      color: done ? OrdoColors.mint : OrdoColors.textFaint,
    ),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: Icon(Icons.chevron_right, color: OrdoColors.textFaint),
    onTap: onTap,
  );
}

/// The picker's answer; a null [app] stops reading that bank.
class _AppChoice {
  const _AppChoice(this.app);

  final String? app;
}

class _AppPicker extends ConsumerStatefulWidget {
  const _AppPicker({required this.bank, required this.current});

  final String bank;
  final String? current;

  @override
  ConsumerState<_AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends ConsumerState<_AppPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final apps = ref.watch(installedAppsProvider);
    final q = _query.trim().toLowerCase();
    return AlertDialog(
      title: Text('¿Cuál es la app de ${widget.bank}?'),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          children: [
            TextField(
              key: const Key('notifications.search'),
              decoration: const InputDecoration(
                hintText: 'Buscar',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: switch (apps) {
                AsyncData(:final value) => ListView(
                  children: [
                    for (final a in value)
                      if (a.label.toLowerCase().contains(q))
                        ListTile(
                          title: Text(a.label),
                          subtitle: Text(
                            a.id,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          selected: a.id == widget.current,
                          onTap: () =>
                              Navigator.of(context).pop(_AppChoice(a.id)),
                        ),
                  ],
                ),
                AsyncError() => const Center(
                  child: Text('No pudimos leer tus apps.'),
                ),
                _ => const Center(child: CircularProgressIndicator()),
              },
            ),
          ],
        ),
      ),
      actions: [
        if (widget.current != null)
          TextButton(
            onPressed: () => Navigator.of(context).pop(const _AppChoice(null)),
            child: const Text('Dejar de leer'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}

/// The last notifications sent and what came of each. Copying one is how new
/// formats get their rules.
class _RecentCard extends ConsumerWidget {
  const _RecentCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recent = ref.watch(sentNotificationsProvider);
    final small = Theme.of(context).textTheme.bodySmall;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: CardHeader(
              'Últimas leídas',
              icon: Icons.history,
              trailing: IconButton(
                key: const Key('notifications.refresh'),
                tooltip: 'Actualizar',
                icon: const Icon(Icons.refresh, size: 20),
                onPressed: () async {
                  await ref.read(syncControllerProvider).syncNow();
                  ref.invalidate(sentNotificationsProvider);
                },
              ),
            ),
          ),
          switch (recent) {
            AsyncData(value: []) => Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Aquí verás cada notificación que Ordo lea y qué hizo con '
                'ella.',
                style: small,
              ),
            ),
            AsyncData(:final value) => Column(
              children: [
                for (final n in value)
                  ListTile(
                    title: Text(n.title.isEmpty ? n.text : n.title),
                    subtitle: Text(
                      n.title.isEmpty ? _detail(n) : '${n.text}\n${_detail(n)}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Copiar texto',
                      icon: const Icon(Icons.copy, size: 18),
                      onPressed: () => unawaited(_copy(context, n)),
                    ),
                  ),
              ],
            ),
            AsyncError() => Padding(
              padding: const EdgeInsets.all(12),
              child: Text('Necesitas conexión para verlas.', style: small),
            ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ],
      ),
    );
  }

  static String _detail(SentNotification n) {
    final at = DateFormat('d MMM, h:mm a', 'es').format(n.postedAt.toLocal());
    return '${_label(n)} · $at';
  }

  static String _label(SentNotification n) => switch (n.outcome) {
    CaptureOutcome.parsed => 'Registrada en Movimientos',
    CaptureOutcome.unparsed => 'Ordo aún no entiende este formato',
    CaptureOutcome.ignored => 'Ignorada: ${n.reason ?? 'sin movimiento'}',
    CaptureOutcome.failed => 'No se pudo procesar',
  };

  static Future<void> _copy(BuildContext context, SentNotification n) async {
    await Clipboard.setData(ClipboardData(text: '${n.title}\n${n.text}'));
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Texto copiado')));
    }
  }
}
