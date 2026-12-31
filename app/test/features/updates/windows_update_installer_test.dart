@TestOn('windows')
library;

import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/features/updates/data/windows_update_installer.dart';
import 'package:ordo/features/updates/domain/update_ports.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('ordo/updates');

  late Directory temp;
  late Directory root;
  late WindowsUpdateInstaller installer;
  late int restarts;

  void write(String path, String text) => File(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(text);
  String read(String path) => File('${root.path}/$path').readAsStringSync();
  List<String> folders() => [
    for (final d in root.listSync().whereType<Directory>())
      d.path.split(RegExp(r'[\\/]')).last,
  ]..sort();

  setUp(() async {
    // As in the folder of a user with accents and spaces.
    temp = await Directory.systemTemp.createTemp('ordo ñ ');
    root = Directory('${temp.path}/Programs/Ordo');
    write('${root.path}/ordo.exe', 'launcher');
    write('${root.path}/app-9/ordo.exe', 'v9');
    installer = WindowsUpdateInstaller(
      root,
      closing: Duration.zero,
      retry: const Duration(milliseconds: 10),
    );
    restarts = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'installed') return {'code': 9, 'name': '0.1.9'};
      restarts++;
      return true;
    });
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    await temp.delete(recursive: true);
  });

  /// A ZIP like the published one.
  Future<File> pack({List<String> without = const []}) async {
    final stage = '${temp.path}/stage';
    write('$stage/Instalar Ordo.cmd', 'cmd');
    write('$stage/Ordo/ordo.exe', 'new launcher');
    for (final file in ['ordo.exe', 'flutter_windows.dll', 'data/app.so']) {
      if (!without.contains(file)) write('$stage/Ordo/app-10/$file', 'v10');
    }
    final zip = File('${temp.path}/ordo-update.zip');
    final made = await Process.run(
      '${Platform.environment['SystemRoot']}/System32/tar.exe',
      ['-a', '-cf', zip.path, '-C', stage, 'Instalar Ordo.cmd', 'Ordo'],
    );
    expect(made.exitCode, 0, reason: '${made.stderr}');
    return zip;
  }

  Future<InstallOutcome> install(File zip) => installer.install(
    zip.path,
    sha256: '${crypto.sha256.convert(zip.readAsBytesSync())}',
  );

  test('adds the new version next to the one in use', () async {
    final zip = await pack();
    expect(await install(zip), InstallOutcome.installed);
    expect(restarts, 1);
    expect(folders(), ['app-10', 'app-9']);
    expect(read('app-10/ordo.exe'), 'v10');
    expect(read('app-10/data/app.so'), 'v10');
    expect(read('app-9/ordo.exe'), 'v9');
    expect(read('ordo.exe'), 'launcher');
    expect(zip.existsSync(), isFalse);
  });

  test('a file that is not the published one is not installed', () async {
    final zip = await pack();
    expect(
      await installer.install(zip.path, sha256: 'a' * 64),
      InstallOutcome.damaged,
    );
    expect(folders(), ['app-9']);
    expect(restarts, 0);
    expect(zip.existsSync(), isFalse);
  });

  test('neither an incomplete version nor another file installs', () async {
    expect(
      await install(await pack(without: ['data/app.so'])),
      InstallOutcome.failed,
    );
    write('${temp.path}/other.zip', 'not a zip');
    expect(
      await install(File('${temp.path}/other.zip')),
      InstallOutcome.failed,
    );
    expect(folders(), ['app-9']);
    expect(restarts, 0);
  });

  test('repeats an update that was interrupted or did not work', () async {
    write('${root.path}/app-10.partial/data/old.bin', 'half');
    write('${root.path}/app-10/ordo.exe', 'broken');
    expect(await install(await pack()), InstallOutcome.installed);
    expect(folders(), ['app-10', 'app-9']);
    expect(read('app-10/ordo.exe'), 'v10');
    expect(File('${root.path}/app-10/data/old.bin').existsSync(), isFalse);
  });

  test('once it works, older versions and leftovers go', () async {
    write('${root.path}/app-8/ordo.exe', 'v8');
    write('${root.path}/app-10/ordo.exe', 'v10');
    write('${root.path}/app-11.partial/ordo.exe', 'half');
    write('${root.path}/app-7.old/ordo.exe', 'v7');
    write('${root.path}/notes/mine.txt', 'mine');
    expect(await installer.installed(), (code: 9, name: '0.1.9'));
    expect(folders(), ['app-10', 'app-9', 'notes']);
  });

  test('only for an app installed with its launcher', () {
    WindowsUpdateInstaller? of(String exe) =>
        WindowsUpdateInstaller.ofExecutable(File(exe));
    expect(of('${root.path}/app-9/ordo.exe'), isNotNull);
    expect(of('${root.path}/ordo.exe'), isNull);
    write('${temp.path}/x64/app-9/ordo.exe', 'v9');
    expect(of('${temp.path}/x64/app-9/ordo.exe'), isNull);
  });
}
