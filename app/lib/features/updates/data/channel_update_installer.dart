import 'package:flutter/services.dart';
import 'package:ordo/features/updates/domain/app_release.dart';
import 'package:ordo/features/updates/domain/update_ports.dart';

/// Talks to `UpdateChannelHandler.kt`.
final class ChannelUpdateInstaller implements UpdateInstaller {
  const ChannelUpdateInstaller();

  static const _channel = MethodChannel('ordo/updates');

  @override
  bool get restarts => false;

  @override
  Future<InstalledVersion> installed() async {
    final m = (await _channel.invokeMapMethod<String, Object?>('installed'))!;
    return (code: m['code']! as int, name: m['name']! as String);
  }

  @override
  Future<InstallOutcome> install(String path, {required String sha256}) async {
    final outcome = await _channel.invokeMethod<String>('install', {
      'path': path,
      'sha256': sha256,
    });
    return InstallOutcome.values.asNameMap()[outcome] ?? InstallOutcome.failed;
  }
}
