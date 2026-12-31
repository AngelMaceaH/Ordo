import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/features/lock/presentation/lock_providers.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/updates/presentation/update_providers.dart';

/// Offers a new version when the user is doing nothing else: on [quiet]
/// pages, unlocked, with no window nor keyboard open.
class UpdateWatcher extends ConsumerStatefulWidget {
  const UpdateWatcher({required this.quiet, required this.child, super.key});

  /// Whether this page may be interrupted.
  final bool quiet;
  final Widget child;

  @override
  ConsumerState<UpdateWatcher> createState() => _UpdateWatcherState();
}

class _UpdateWatcherState extends ConsumerState<UpdateWatcher> {
  /// So that it does not come up under a finger.
  static const _wait = Duration(milliseconds: 1500);

  Timer? _timer;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    if (ref.read(updateInstallerProvider) == null) return;
    void check() =>
        unawaited(ref.read(updateProvider.notifier).checkSometimes());
    _lifecycle = AppLifecycleListener(onResume: check);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) check();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  void _offer() {
    _timer = null;
    if (mounted) unawaited(showUpdateDialog(context));
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(updateInstallerProvider) == null) return widget.child;
    final offer = ref.watch(
      updateProvider.select((s) => s.release != null && !s.postponed),
    );
    final free =
        widget.quiet &&
        !ref.watch(appLockProvider.select((lock) => lock.locked)) &&
        // The close of the month goes first.
        ref.watch(pendingCloseProvider) == null &&
        (ModalRoute.isCurrentOf(context) ?? true) &&
        MediaQuery.viewInsetsOf(context).bottom == 0;
    if (offer && free) {
      _timer ??= Timer(_wait, _offer);
    } else {
      _timer?.cancel();
      _timer = null;
    }
    return widget.child;
  }
}

/// Tells about the new version and installs it. Closing it is "later".
Future<void> showUpdateDialog(BuildContext context) async {
  final updates = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(updateProvider.notifier);
  await showDialog<void>(
    context: context,
    builder: (_) => const UpdateDialog(),
  );
  await updates.later();
}

class UpdateDialog extends ConsumerWidget {
  const UpdateDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(updateProvider);
    final release = status.release;
    if (release == null) return const SizedBox.shrink();
    final small = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: OrdoColors.textMuted);
    final restarts = ref.watch(updateInstallerProvider)?.restarts ?? false;
    final megas = (release.sizeBytes / (1024 * 1024)).ceil();
    final downloading = status.step == UpdateStep.downloading;
    return PopScope(
      canPop: !downloading,
      child: AlertDialog(
        scrollable: true,
        title: const Text('Hay una versión nueva'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // As wide as it can be, with or without a long text.
            const SizedBox(width: double.maxFinite),
            Text('Versión ${release.name} · $megas MB', style: small),
            if (release.notes.isNotEmpty) ...[
              const SizedBox(height: OrdoSpace.sm),
              Text(release.notes),
            ],
            const SizedBox(height: OrdoSpace.md),
            if (status.busy) ...[
              LinearProgressIndicator(
                key: const Key('update.progress'),
                value: downloading ? status.progress : null,
              ),
              const SizedBox(height: OrdoSpace.sm),
              Text(
                downloading
                    ? 'Descargando… ${(status.progress * 100).floor()} %'
                    : restarts
                    ? 'Instalando… Ordo se reiniciará en un momento.'
                    : 'Instalando… Si Android te pide permiso o analizar la '
                          'app, acéptalo.',
                style: small,
              ),
            ] else if (status.problem case final problem?)
              Text(
                problem,
                key: const Key('update.problem'),
                style: TextStyle(color: OrdoColors.warning),
              )
            else
              Text(
                '${restarts ? 'Ordo se reinicia al terminar.' : 'Ordo se '
                          'cierra al terminar; ábrelo de nuevo.'} '
                'Tus datos y ajustes se conservan.',
                style: small,
              ),
          ],
        ),
        actions: downloading
            ? null
            : [
                TextButton(
                  key: const Key('update.later'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Más tarde'),
                ),
                // The system's own window may be left without an answer: only
                // "later" stays then.
                if (!status.busy)
                  FilledButton(
                    key: const Key('update.install'),
                    onPressed: ref.read(updateProvider.notifier).update,
                    child: Text(
                      status.problem == null ? 'Actualizar' : 'Reintentar',
                    ),
                  ),
              ],
      ),
    );
  }
}
