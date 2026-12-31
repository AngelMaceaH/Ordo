import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/updates/data/channel_update_installer.dart';
import 'package:ordo/features/updates/data/supabase_release_source.dart';
import 'package:ordo/features/updates/data/windows_update_installer.dart';
import 'package:ordo/features/updates/domain/app_release.dart';
import 'package:ordo/features/updates/domain/update_ports.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Null where the app does not update itself: on other systems, on Windows
/// when it was not installed with its ZIP, and while developing, when any
/// published version would look newer.
final updateInstallerProvider = Provider<UpdateInstaller?>((ref) {
  if (!kReleaseMode || kIsWeb) return null;
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => const ChannelUpdateInstaller(),
    TargetPlatform.windows => WindowsUpdateInstaller.ofThisApp(),
    _ => null,
  };
});

final releaseSourceProvider = Provider<ReleaseSource>(
  (ref) => defaultTargetPlatform == TargetPlatform.windows
      ? SupabaseReleaseSource.windows(ref.watch(supabaseClientProvider))
      : SupabaseReleaseSource.android(ref.watch(supabaseClientProvider)),
);

enum UpdateStep { idle, downloading, installing }

@immutable
final class UpdateStatus {
  const UpdateStatus({
    this.installed,
    this.release,
    this.postponed = false,
    this.step = UpdateStep.idle,
    this.progress = 0,
    this.problem,
  });

  final InstalledVersion? installed;

  /// A version newer than [installed].
  final AppRelease? release;

  /// The user chose to leave [release] for later.
  final bool postponed;
  final UpdateStep step;

  /// Of the download, from 0 to 1.
  final double progress;

  /// Why the last attempt did not work, for the user.
  final String? problem;

  bool get busy => step != UpdateStep.idle;

  UpdateStatus _at(UpdateStep step, {double progress = 0, String? problem}) =>
      UpdateStatus(
        installed: installed,
        release: release,
        postponed: postponed,
        step: step,
        progress: progress,
        problem: problem,
      );
}

final updateProvider = NotifierProvider<UpdateController, UpdateStatus>(
  UpdateController.new,
);

class UpdateController extends Notifier<UpdateStatus> {
  static const _laterKey = 'ordo.update.later';

  /// Between the checks the app makes by itself.
  static const checkEvery = Duration(hours: 3);

  /// How long "Más tarde" lasts.
  static const laterFor = Duration(days: 1);

  DateTime? _checkedAt;

  /// Changes when the user stops waiting for the system, whose answer to that
  /// attempt no longer counts.
  int _attempt = 0;

  @override
  UpdateStatus build() => const UpdateStatus();

  /// Looks for a new version now and then. Failing is no news: it tries again
  /// the next time.
  Future<void> checkSometimes() async {
    final last = _checkedAt;
    final now = DateTime.now();
    if (last != null && now.difference(last) < checkEvery) return;
    _checkedAt = now;
    if (!await check()) _checkedAt = null;
  }

  /// Looks for a new version; false when it could not.
  Future<bool> check() async {
    final installer = ref.read(updateInstallerProvider);
    if (installer == null || state.busy) return true;
    try {
      final installed = await installer.installed();
      final latest = await ref.read(releaseSourceProvider).latest();
      final release = latest != null && latest.isNewerThan(installed)
          ? latest
          : null;
      final postponed = release != null && await _postponed(release);
      if (!ref.mounted || state.busy) return true;
      state = UpdateStatus(
        installed: installed,
        release: release,
        postponed: postponed,
      );
      return true;
    } on Object {
      return false;
    }
  }

  /// Downloads and installs the new version. The app is closed when it
  /// works, so coming back from here usually means it did not.
  Future<void> update() async {
    final installer = ref.read(updateInstallerProvider);
    final release = state.release;
    if (installer == null || release == null || state.busy) return;
    state = state._at(UpdateStep.downloading);
    final String path;
    try {
      path = await ref
          .read(releaseSourceProvider)
          .download(
            release,
            onProgress: (p) {
              // Enough for the bar, without a rebuild for every piece.
              if (ref.mounted && p - state.progress >= 0.01) {
                state = state._at(UpdateStep.downloading, progress: p);
              }
            },
          );
    } on Object {
      if (ref.mounted) {
        state = state._at(
          UpdateStep.idle,
          problem:
              'No se pudo descargar. Revisa tu conexión e intenta otra '
              'vez.',
        );
      }
      return;
    }
    if (!ref.mounted) return;
    state = state._at(UpdateStep.installing);
    final attempt = ++_attempt;
    var outcome = InstallOutcome.failed;
    try {
      outcome = await installer.install(path, sha256: release.sha256);
    } on Object {
      // Told below, like any other failure.
    }
    if (!ref.mounted || attempt != _attempt) return;
    state = state._at(
      UpdateStep.idle,
      problem: installer.restarts
          ? _windowsProblem(outcome)
          : _androidProblem(outcome),
    );
  }

  /// Not now: it is offered again after [laterFor].
  Future<void> later() async {
    final release = state.release;
    if (release == null || state.step == UpdateStep.downloading) return;
    _attempt++;
    state = UpdateStatus(
      installed: state.installed,
      release: release,
      postponed: true,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      final until = DateTime.now().add(laterFor).millisecondsSinceEpoch;
      await prefs.setString(_laterKey, '${release.code}:$until');
    } on Exception {
      // Only remembered until the app closes.
    }
  }

  static Future<bool> _postponed(AppRelease release) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final parts = prefs.getString(_laterKey)?.split(':');
      if (parts == null || parts.length != 2) return false;
      final until = int.tryParse(parts[1]) ?? 0;
      return parts[0] == '${release.code}' &&
          DateTime.now().millisecondsSinceEpoch < until;
    } on Exception {
      return false;
    }
  }

  static String? _androidProblem(InstallOutcome outcome) => switch (outcome) {
    InstallOutcome.installed || InstallOutcome.cancelled => null,
    InstallOutcome.blocked =>
      'Tu teléfono bloqueó la instalación (Play Protect o el Bloqueador '
          'automático). Tu versión actual sigue funcionando.',
    InstallOutcome.noSpace =>
      'No hay espacio en tu teléfono. Libera un poco e intenta otra vez.',
    InstallOutcome.damaged =>
      'La descarga llegó dañada y no se instaló. Intenta otra vez.',
    InstallOutcome.failed =>
      'Android no pudo instalarla. Tu versión actual sigue funcionando.',
  };

  static String? _windowsProblem(InstallOutcome outcome) => switch (outcome) {
    InstallOutcome.cancelled => null,
    // It should have closed by now.
    InstallOutcome.installed =>
      'Ya está instalada. Cierra Ordo y ábrelo de nuevo para usarla.',
    InstallOutcome.damaged =>
      'La descarga llegó dañada y no se instaló. Intenta otra vez.',
    InstallOutcome.blocked || InstallOutcome.noSpace || InstallOutcome.failed =>
      'No se pudo instalar. Revisa que haya espacio en el disco e intenta '
          'otra vez. Tu versión actual sigue funcionando.',
  };
}
