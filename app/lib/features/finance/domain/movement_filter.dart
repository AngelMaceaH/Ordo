import 'package:ordo/features/finance/domain/entities/transaction.dart';

/// Order of the movements list.
enum MovementSort {
  newest('Más recientes'),
  oldest('Más antiguos'),
  largest('Mayor monto'),
  smallest('Menor monto');

  const MovementSort(this.label);

  final String label;
}

/// What the movements page shows, besides the date range (which decides
/// what is loaded).
final class MovementFilter {
  const MovementFilter({
    this.query = '',
    this.direction,
    this.accountId,
    this.categoryId,
    this.sort = MovementSort.newest,
  });

  /// Free text matched against merchant, note, account name and amount.
  final String query;

  /// Only this kind of movement; null for all. Expenses leave out the money
  /// lent, which is not spending.
  final TransactionDirection? direction;

  /// Only this account; null for all.
  final String? accountId;

  /// Only this category and its parts, or [noCategory]; null for all.
  final String? categoryId;

  /// Stands for the expenses without a category.
  static const String noCategory = '';

  final MovementSort sort;

  bool get isDefault =>
      query.trim().isEmpty &&
      direction == null &&
      accountId == null &&
      categoryId == null &&
      sort == MovementSort.newest;

  MovementFilter copyWith({
    String? query,
    TransactionDirection? Function()? direction,
    String? Function()? accountId,
    String? Function()? categoryId,
    MovementSort? sort,
  }) => MovementFilter(
    query: query ?? this.query,
    direction: direction == null ? this.direction : direction(),
    accountId: accountId == null ? this.accountId : accountId(),
    categoryId: categoryId == null ? this.categoryId : categoryId(),
    sort: sort ?? this.sort,
  );
}

/// Lowercase without accents, so "ines" finds "Inés".
String foldForSearch(String s) {
  const from = 'áàäâãéèëêíìïîóòöôõúùüûñç';
  const to = 'aaaaaeeeeiiiiooooouuuunc';
  final lower = s.toLowerCase();
  final out = StringBuffer();
  for (final ch in lower.split('')) {
    final i = from.indexOf(ch);
    out.write(i < 0 ? ch : to[i]);
  }
  return out.toString();
}

/// The [transactions] that match [filter], in its order. [accountNames] maps
/// account ids to names so the search can find movements by account, and
/// [wholes] each category id to the main one it is a part of.
List<Transaction> applyMovementFilter(
  Iterable<Transaction> transactions,
  MovementFilter filter, {
  Map<String, String> accountNames = const {},
  Map<String, String> wholes = const {},
}) {
  final words = foldForSearch(
    filter.query,
  ).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

  bool matches(Transaction t) {
    if (filter.direction != null && t.direction != filter.direction) {
      return false;
    }
    if (filter.direction == TransactionDirection.expense && t.loan != null) {
      return false;
    }
    if (filter.accountId != null &&
        t.accountId != filter.accountId &&
        t.toAccountId != filter.accountId) {
      return false;
    }
    final category = filter.categoryId;
    if (category == MovementFilter.noCategory) {
      if (t.direction != TransactionDirection.expense ||
          t.loan != null ||
          // One of a deleted category has none either.
          wholes.containsKey(t.categoryId)) {
        return false;
      }
    } else if (category != null &&
        t.categoryId != category &&
        wholes[t.categoryId] != category) {
      return false;
    }
    if (words.isEmpty) return true;
    final minor = t.amount.minorUnits;
    final whole = minor ~/ t.amount.currency.factor;
    final cents = (minor % t.amount.currency.factor).toString().padLeft(
      t.amount.currency.decimals,
      '0',
    );
    final haystack = foldForSearch(
      [
        t.merchant ?? '',
        t.note ?? '',
        accountNames[t.accountId] ?? '',
        accountNames[t.toAccountId] ?? '',
        // "2960", "2960.00" and "2,960" all find L 2,960.00.
        '$whole', '$whole.$cents', _grouped(whole),
      ].join(' '),
    );
    return words.every(haystack.contains);
  }

  final out = transactions.where(matches).toList();
  int byDate(Transaction a, Transaction b) =>
      a.occurredAt.compareTo(b.occurredAt);
  int byAmount(Transaction a, Transaction b) =>
      a.amount.minorUnits.compareTo(b.amount.minorUnits);
  out.sort(
    switch (filter.sort) {
      MovementSort.newest => (a, b) => byDate(b, a),
      MovementSort.oldest => byDate,
      // Ties keep the newest first.
      MovementSort.largest => (a, b) {
        final c = byAmount(b, a);
        return c != 0 ? c : byDate(b, a);
      },
      MovementSort.smallest => (a, b) {
        final c = byAmount(a, b);
        return c != 0 ? c : byDate(b, a);
      },
    },
  );
  return out;
}

String _grouped(int n) {
  final s = n.toString();
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}
