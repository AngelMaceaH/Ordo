import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/features/planning/domain/budget_suggestion.dart';

int _l(int lempiras) => lempiras * 100;

void main() {
  const names = {
    'super': 'Comida para el hogar',
    'fun': 'Entretenimiento',
    'health': 'Salud',
    'loan': 'Préstamos',
    'extra': 'Imprevistos',
  };

  test('needs follow the spending, wants stop at their share', () {
    final s = suggestBudgets(
      income: _l(34000),
      categories: names,
      typical: {'super': _l(2833), 'fun': _l(3182), 'extra': _l(900)},
      fixed: {'loan': 258637},
    );
    expect(s, {
      'super': _l(3100), // 2,833 + 10%
      'fun': _l(1700), // 5% of the income, not the 3,182 spent
      'health': _l(1350), // no spending: 4%
      'loan': _l(2600), // the installment
      'extra': _l(1350), // a reserve, whatever was spent
    });
  });

  test('without a loan there is no budget for loans', () {
    final s = suggestBudgets(
      income: _l(34000),
      categories: names,
      typical: const {},
    );
    expect(s.containsKey('loan'), isFalse);
  });

  test('stays within the share of the income, cutting wants first', () {
    final s = suggestBudgets(
      income: _l(10000),
      categories: names,
      typical: {'super': _l(5000), 'fun': _l(3000)},
      fixed: {'loan': _l(1500)},
    );
    expect(
      s.values.fold(0, (a, b) => a + b),
      lessThanOrEqualTo(_l(8000)),
    );
    expect(s['loan'], _l(1500));
    expect(s['super'], _l(5450));
    expect(s['fun'], lessThan(_l(500)));
  });

  test('fixed payments are never cut', () {
    final s = suggestBudgets(
      income: _l(1000),
      categories: names,
      typical: {'super': _l(5000)},
      fixed: {'loan': _l(900), 'fun': _l(350)},
    );
    expect(s['loan'], _l(900));
    expect(s['fun'], _l(350));
  });

  test('nothing to suggest without an income', () {
    expect(
      suggestBudgets(income: 0, categories: names, typical: const {}),
      isEmpty,
    );
  });
}
