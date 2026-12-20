/// The user's own Kash users. A Kash transfer to one of them is a move
/// between the user's accounts, so capture does not record it as an expense.
abstract interface class KashHandlesRepository {
  Future<List<String>> fetch();

  /// Throws [KashHandlesFailure] when offline or the server rejects them.
  Future<void> save(List<String> handles);
}

final class KashHandlesFailure implements Exception {
  const KashHandlesFailure([this.cause]);

  final Object? cause;

  @override
  String toString() => 'KashHandlesFailure($cause)';
}

abstract final class KashHandles {
  static final RegExp _valid = RegExp(r'^[a-z0-9._-]{2,40}$');

  /// "#amacea2, #Otro" -> ["amacea2", "otro"]; null when any entry is
  /// invalid or there are more than 5.
  static List<String>? parse(String raw) {
    final out = <String>[];
    for (final part in raw.split(RegExp(r'[\s,;]+'))) {
      final h = part.trim().replaceFirst('#', '').toLowerCase();
      if (h.isEmpty) continue;
      if (!_valid.hasMatch(h)) return null;
      if (!out.contains(h)) out.add(h);
    }
    return out.length <= 5 ? out : null;
  }

  static String format(List<String> handles) =>
      handles.map((h) => '#$h').join(', ');
}
