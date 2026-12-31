import 'package:ordo/features/updates/domain/app_release.dart';

/// Where new versions are published.
abstract interface class ReleaseSource {
  /// The newest version, or null when there is none.
  Future<AppRelease?> latest();

  /// Downloads [release] and returns the path of the file. [onProgress] goes
  /// from 0 to 1.
  Future<String> download(
    AppRelease release, {
    required void Function(double) onProgress,
  });
}

enum InstallOutcome {
  installed,

  /// The user said no to the system.
  cancelled,

  /// Stopped by the device's protection.
  blocked,
  noSpace,

  /// The file is not the one that was published.
  damaged,
  failed,
}

/// Installs a new version over this one.
abstract interface class UpdateInstaller {
  /// Whether Ordo opens again by itself in the new version.
  bool get restarts;

  Future<InstalledVersion> installed();

  /// Checks the file against [sha256] and installs it. When it works the app
  /// is usually closed before this returns.
  Future<InstallOutcome> install(String path, {required String sha256});
}
