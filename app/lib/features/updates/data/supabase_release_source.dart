import 'dart:io';

import 'package:ordo/features/updates/data/file_download.dart';
import 'package:ordo/features/updates/domain/app_release.dart';
import 'package:ordo/features/updates/domain/update_ports.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The versions for one platform. Each has its own table, so that no app is
/// offered a file of the other; the files share the private bucket
/// `app-releases`.
final class SupabaseReleaseSource implements ReleaseSource {
  const SupabaseReleaseSource.android(this._client)
    : _table = 'app_releases',
      _file = 'ordo-update.apk';

  const SupabaseReleaseSource.windows(this._client)
    : _table = 'windows_releases',
      _file = 'ordo-update.zip';

  final SupabaseClient _client;
  final String _table;
  final String _file;

  static const _timeout = Duration(seconds: 20);

  /// Enough to start the download; it goes on after that.
  static const _linkSeconds = 120;

  @override
  Future<AppRelease?> latest() async {
    final row = await _client
        .from(_table)
        .select('version_code, version_name, path, size_bytes, sha256, notes')
        .order('version_code', ascending: false)
        .limit(1)
        .maybeSingle()
        .timeout(_timeout);
    if (row == null) return null;
    return AppRelease(
      code: row['version_code'] as int,
      name: row['version_name'] as String,
      path: row['path'] as String,
      sizeBytes: row['size_bytes'] as int,
      sha256: row['sha256'] as String,
      notes: row['notes'] as String,
    );
  }

  @override
  Future<String> download(
    AppRelease release, {
    required void Function(double) onProgress,
  }) async {
    final url = await _client.storage
        .from('app-releases')
        .createSignedUrl(release.path, _linkSeconds)
        .timeout(_timeout);
    final folder = await getTemporaryDirectory();
    final file = File('${folder.path}/$_file');
    await downloadFile(
      Uri.parse(url),
      file,
      size: release.sizeBytes,
      onProgress: onProgress,
    );
    return file.path;
  }
}
