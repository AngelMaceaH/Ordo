import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/services.dart';
import 'package:ordo/features/updates/domain/app_release.dart';
import 'package:ordo/features/updates/domain/update_ports.dart';

/// Installs each version in its own folder, `app-<code>`, next to the
/// launcher that opens the newest (`windows/runner/launcher.cpp`). The version
/// in use is never touched, and the new one only counts once its folder has
/// its final name: whatever interrupts it, Ordo still opens.
final class WindowsUpdateInstaller implements UpdateInstaller {
  WindowsUpdateInstaller(
    this._root, {
    this._closing = const Duration(seconds: 20),
    this._retry = const Duration(milliseconds: 500),
  });

  static const _channel = MethodChannel('ordo/updates');
  static final _folder = RegExp(r'^app-(\d{1,9})$');

  /// The folder of the launcher.
  final Directory _root;

  /// How long this app may take to close.
  final Duration _closing;
  final Duration _retry;

  bool _cleaned = false;

  /// Null when this app was not installed with its launcher, as when it runs
  /// from the build folder.
  static WindowsUpdateInstaller? ofThisApp() =>
      ofExecutable(File(Platform.resolvedExecutable));

  static WindowsUpdateInstaller? ofExecutable(File exe) {
    final root = exe.parent.parent;
    return _folder.hasMatch(_name(exe.parent)) &&
            File('${root.path}/ordo.exe').existsSync()
        ? WindowsUpdateInstaller(root)
        : null;
  }

  @override
  bool get restarts => true;

  /// Being asked means that this version works, so the first time it also
  /// deletes what older ones left.
  @override
  Future<InstalledVersion> installed() async {
    final m = (await _channel.invokeMapMethod<String, Object?>('installed'))!;
    final version = (code: m['code']! as int, name: m['name']! as String);
    if (!_cleaned) {
      _cleaned = true;
      await _clean(version.code);
    }
    return version;
  }

  @override
  Future<InstallOutcome> install(String path, {required String sha256}) async {
    final zip = File(path);
    try {
      final digest = await crypto.sha256.bind(zip.openRead()).first;
      if ('$digest' != sha256) return InstallOutcome.damaged;
      if (!await _unpack(zip)) return InstallOutcome.failed;
    } on IOException {
      return InstallOutcome.failed;
    } finally {
      await _delete(zip);
    }
    if (await _channel.invokeMethod<bool>('restart') ?? false) {
      // Closed before this ends.
      await Future<void>.delayed(_closing);
    }
    return InstallOutcome.installed;
  }

  /// The ZIP is the one for installing by hand: `Ordo/app-<code>/...`.
  Future<bool> _unpack(File zip) async {
    final code = await _codeIn(zip);
    if (code == null) return false;
    final target = Directory('${_root.path}/app-$code');
    final partial = Directory('${target.path}.partial');
    if (partial.existsSync()) await partial.delete(recursive: true);
    await partial.create();
    try {
      final unpacked = await _tar([
        '-xf',
        zip.path,
        '-C',
        partial.path,
        '--strip-components',
        '2',
        'Ordo/app-$code/*',
      ]);
      if (unpacked == null) return false;
      for (final file in ['ordo.exe', 'flutter_windows.dll', 'data/app.so']) {
        if (!File('${partial.path}/$file').existsSync()) return false;
      }
      // Installed before, but it did not work.
      if (target.existsSync()) await _discard(target);
      await _rename(partial, target.path);
      return true;
    } finally {
      await _delete(partial);
    }
  }

  static Future<int?> _codeIn(File zip) async {
    final names = await _tar(['-tf', zip.path]);
    if (names == null) return null;
    final code = RegExp(
      r'^Ordo/app-(\d{1,9})/ordo\.exe\r?$',
      multiLine: true,
    ).firstMatch(names)?.group(1);
    return code == null ? null : int.parse(code);
  }

  /// Runs the tar of Windows, which also reads ZIP files; null when it fails.
  static Future<String?> _tar(List<String> arguments) async {
    final windows = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    final result = await Process.run('$windows/System32/tar.exe', arguments);
    return result.exitCode == 0 ? result.stdout as String : null;
  }

  /// An antivirus may hold new files for a moment.
  Future<void> _rename(Directory from, String to) async {
    for (var tries = 1; ; tries++) {
      try {
        await from.rename(to);
        return;
      } on FileSystemException {
        if (tries == 10) rethrow;
        await Future<void>.delayed(_retry);
      }
    }
  }

  /// Older versions and unfinished updates. What is still in use stays for
  /// the next time.
  Future<void> _clean(int current) async {
    try {
      await for (final folder in _root.list()) {
        if (folder is! Directory) continue;
        final name = _name(folder);
        final code = int.tryParse(_folder.firstMatch(name)?.group(1) ?? '');
        if (code != null && code < current) {
          await _discard(folder);
        } else if (RegExp(r'^app-\d+\.(partial|old)$').hasMatch(name)) {
          await _delete(folder);
        }
      }
    } on FileSystemException {
      // Only takes up space.
    }
  }

  /// Renamed first, so that the launcher never sees it half deleted.
  static Future<void> _discard(Directory folder) async {
    final old = Directory('${folder.path}.old');
    await _delete(old);
    await folder.rename(old.path);
    await _delete(old);
  }

  static Future<void> _delete(FileSystemEntity entity) async {
    try {
      if (entity.existsSync()) await entity.delete(recursive: true);
    } on FileSystemException {
      // Tried again the next time Ordo opens.
    }
  }

  static String _name(Directory folder) =>
      folder.path.split(RegExp(r'[\\/]')).last;
}
