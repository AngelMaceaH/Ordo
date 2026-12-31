import 'dart:async';

import 'package:ordo/features/updates/domain/app_release.dart';
import 'package:ordo/features/updates/domain/update_ports.dart';

AppRelease newRelease({int code = 2, String notes = 'Más rápido.'}) =>
    AppRelease(
      code: code,
      name: '0.1.$code',
      path: 'android/ordo-$code.apk',
      sizeBytes: 24050683,
      sha256: 'a' * 64,
      notes: notes,
    );

/// A phone with version 1.
final class FakeInstaller implements UpdateInstaller {
  FakeInstaller([this.outcome = InstallOutcome.cancelled]);

  /// As on Windows.
  @override
  bool restarts = false;

  InstallOutcome outcome;

  /// Digests of what it was asked to install.
  final asked = <String>[];

  /// While set, Android has not answered.
  Completer<InstallOutcome>? waiting;

  @override
  Future<InstalledVersion> installed() async => (code: 1, name: '0.1.1');

  @override
  Future<InstallOutcome> install(String path, {required String sha256}) {
    asked.add(sha256);
    return waiting?.future ?? Future.value(outcome);
  }
}

final class FakeReleases implements ReleaseSource {
  FakeReleases(this.release, {this.offline = false});

  AppRelease? release;
  bool offline;
  int checks = 0;

  /// While set, the download is halfway.
  Completer<void>? downloading;

  @override
  Future<AppRelease?> latest() async {
    checks++;
    if (offline) throw Exception('offline');
    return release;
  }

  @override
  Future<String> download(
    AppRelease release, {
    required void Function(double) onProgress,
  }) async {
    onProgress(0.5);
    await downloading?.future;
    if (offline) throw Exception('offline');
    onProgress(1);
    return 'ordo-update.apk';
  }
}
