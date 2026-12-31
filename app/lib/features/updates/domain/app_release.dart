import 'package:meta/meta.dart';

/// The version of Ordo on this device.
typedef InstalledVersion = ({int code, String name});

/// A published version of the app.
@immutable
final class AppRelease {
  const AppRelease({
    required this.code,
    required this.name,
    required this.path,
    required this.sizeBytes,
    required this.sha256,
    this.notes = '',
  });

  /// Rises with every version; the only thing compared.
  final int code;
  final String name;

  /// The file, inside the storage of releases.
  final String path;
  final int sizeBytes;

  /// Lowercase hex digest of the file.
  final String sha256;

  /// What is new, for the user.
  final String notes;

  bool isNewerThan(InstalledVersion installed) => code > installed.code;
}
