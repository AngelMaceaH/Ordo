enum CaptureAliasFailureReason { taken, invalid, network }

final class CaptureAliasFailure implements Exception {
  const CaptureAliasFailure(this.reason, [this.cause]);

  final CaptureAliasFailureReason reason;
  final Object? cause;

  @override
  String toString() => 'CaptureAliasFailure($reason)';
}

/// Alias management needs the server (uniqueness), so it is online-only.
abstract interface class CaptureAliasRepository {
  Future<String?> fetchAlias();

  /// Claims or changes the user's alias. Throws [CaptureAliasFailure].
  Future<String> claim(String alias);
}

abstract final class CaptureAlias {
  static final RegExp _valid = RegExp(r'^[a-z0-9][a-z0-9._-]{1,30}$');

  static String? validate(String? value) {
    final v = (value ?? '').trim().toLowerCase();
    if (v.length < 2) return 'Mínimo 2 caracteres';
    if (!_valid.hasMatch(v)) {
      return 'Solo letras, números, punto, guion y guion bajo';
    }
    return null;
  }

  /// Suggests an alias from a display name: "Ángel Macea" -> "angel".
  static String suggest(String displayName) {
    const accents = {
      'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n', //
    };
    final first = displayName.trim().toLowerCase().split(RegExp(r'\s+')).first;
    final ascii = first.split('').map((c) => accents[c] ?? c).join();
    final cleaned = ascii.replaceAll(RegExp('[^a-z0-9._-]'), '');
    return cleaned.length >= 2 ? cleaned : 'yo';
  }

  /// `ordo@gmail.com` + `angel` -> `ordo+angel@gmail.com`.
  static String? address(String inbox, String alias) {
    final at = inbox.indexOf('@');
    if (at < 1) return null;
    return '${inbox.substring(0, at)}+$alias${inbox.substring(at)}';
  }
}
