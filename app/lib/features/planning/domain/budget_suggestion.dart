/// Share of the income the suggested budgets may add up to, as a percent.
/// The rest is for saving.
const int budgetIncomePercent = 80;

/// Suggested amounts are multiples of this: L50.
const int _step = 5000;

/// How a category behaves when money is short.
enum _Need { need, want, reserve }

/// Usual share of the income per built-in category, in thousandths.
const Map<String, (int, _Need)> _guide = {
  'comida para el hogar': (140, _Need.need),
  'comida para mí': (50, _Need.want),
  'comida fuera de casa': (60, _Need.want),
  'transporte': (80, _Need.need),
  'servicios': (80, _Need.need),
  'educación': (80, _Need.need),
  'hogar': (50, _Need.need),
  'salud': (40, _Need.need),
  'imprevistos': (40, _Need.reserve),
  'entretenimiento': (50, _Need.want),
  'ropa': (30, _Need.want),
  'suscripciones': (20, _Need.want),
  'regalos': (20, _Need.want),
  'otros': (20, _Need.want),
  'comisiones': (10, _Need.want),
};
const (int, _Need) _ownCategory = (20, _Need.want);

/// Category of the loan installments. Its budget is exactly what is due.
const loansCategory = 'préstamos';

int _down(int minor) => minor ~/ _step * _step;
int _up(int minor) => (minor + _step - 1) ~/ _step * _step;

/// A monthly budget for each category, in minor units, from the monthly
/// [income]. Categories where nothing fits are left out.
///
/// Needs get what is usually spent plus 10%; wants get the same but never
/// more than their usual share of the income. A category without spending
/// gets its share. When the total passes [budgetIncomePercent] of the income,
/// wants are cut first (down to half) and then everything but what is fixed.
///
/// [categories] maps ids to names, [typical] ids to what is spent in a month
/// and [fixed] ids to what must be paid every month (installments and fixed
/// payments), which is never cut.
Map<String, int> suggestBudgets({
  required int income,
  required Map<String, String> categories,
  required Map<String, int> typical,
  Map<String, int> fixed = const {},
}) {
  if (income <= 0) return const {};
  final needs = <String, int>{};
  final wants = <String, int>{};
  final due = <String, int>{};
  for (final MapEntry(key: id, value: name) in categories.entries) {
    final key = name.trim().toLowerCase();
    due[id] = _up(fixed[id] ?? 0);
    if (key == loansCategory) continue;
    final (share, need) = _guide[key] ?? _ownCategory;
    final usual = income * share ~/ 1000;
    final spent = (typical[id] ?? 0) * 11 ~/ 10;
    switch (need) {
      case _Need.reserve:
        needs[id] = usual;
      case _Need.need:
        needs[id] = spent == 0 ? usual : spent;
      case _Need.want:
        wants[id] = spent == 0 || spent > usual ? usual : spent;
    }
  }
  int sum(Map<String, int> m) => m.values.fold(0, (a, b) => a + b);
  final loans = [
    for (final id in categories.keys)
      if (!needs.containsKey(id) && !wants.containsKey(id)) due[id]!,
  ].fold(0, (a, b) => a + b);
  final room = income * budgetIncomePercent ~/ 100 - loans;
  final available = room < 0 ? 0 : room;

  void cut(Map<String, int> m, int to) {
    final total = sum(m);
    if (total <= to || total == 0) return;
    m.updateAll((_, v) => v * to ~/ total);
  }

  final half = sum(wants) ~/ 2;
  final leftForWants = available - sum(needs);
  cut(wants, leftForWants < half ? half : leftForWants);
  final flexible = {...needs, ...wants};
  cut(flexible, available);

  return {
    for (final id in categories.keys)
      if (_atLeast(_down(flexible[id] ?? 0), due[id]!) case final v when v > 0)
        id: v,
  };
}

int _atLeast(int value, int floor) => value < floor ? floor : value;
