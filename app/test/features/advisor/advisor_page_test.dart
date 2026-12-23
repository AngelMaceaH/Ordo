import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/features/advisor/domain/advice.dart';
import 'package:ordo/features/advisor/presentation/advisor_page.dart';
import 'package:ordo/features/auth/domain/session_status.dart';

import '../../support/sample_app.dart';

/// Answers with [reply] and remembers what it was asked.
final class _FakeAdvice implements AdviceService {
  _FakeAdvice(this.reply);

  Future<String> Function() reply;
  final asked =
      <({String question, List<String> facts, List<PastQuestion> history})>[];

  @override
  Future<String> explain({
    required String question,
    required List<String> facts,
    required List<PastQuestion> history,
  }) {
    asked.add((question: question, facts: facts, history: history));
    return reply();
  }
}

void main() {
  setUpAll(loadSampleApp);

  Future<void> open(
    WidgetTester tester, {
    bool empty = false,
    AdviceService advice = const NoAdvice(),
  }) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer(empty: empty, advice: advice);
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    container.read(routerProvider).go(AppRoutes.advisor);
    await tester.pumpAndSettle();
  }

  Future<void> ask(WidgetTester tester, String question) async {
    await tester.enterText(
      find.byKey(const Key('advisor.question')),
      question,
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('advisor.ask')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('answers with a verdict and what it is based on', (tester) async {
    await open(tester);
    await ask(tester, 'Un carro de L 900,000');
    expect(find.text('No'), findsOneWidget);
    expect(find.text('Débito y efectivo'), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('advisor.details')));
    await tester.tap(find.byKey(const Key('advisor.details')));
    await tester.pumpAndSettle();
    expect(find.text('Débito y efectivo'), findsOneWidget);
    // The sample has captures to review.
    expect(find.textContaining('por revisar'), findsWidgets);
  });

  testWidgets('answers about the month, not the last purchase', (
    tester,
  ) async {
    final ai = _FakeAdvice(() async => 'Esto es lo que ahorraste.');
    await open(tester, advice: ai);
    await ask(tester, 'Un carro de L 900,000');
    await ask(tester, '¿Cúanto ahorré este mes?');
    expect(find.text('Esto es lo que ahorraste.'), findsNWidgets(2));
    final facts = ai.asked.last.facts;
    expect(facts, contains(startsWith('Este mes, hasta hoy tuvo ingresos')));
    expect(facts, contains(startsWith('El mes pasado')));
    expect(facts.where((f) => f.contains('900,000')), isEmpty);
    expect(facts.length, lessThanOrEqualTo(90));
    expect(facts.every((f) => f.length <= 200), isTrue);
  });

  testWidgets('a later date gets its own verdict', (tester) async {
    final ai = _FakeAdvice(() async => 'Ok');
    await open(tester, advice: ai);
    await ask(tester, 'Un carro de L 900,000');
    await ask(tester, '¿Y si espero 3 meses?');
    expect(find.text('No'), findsNWidgets(2));
    expect(
      ai.asked.last.facts,
      isNot(contains('Fecha de la compra: hoy')),
    );
  });

  testWidgets('a suggestion asks right away', (tester) async {
    final ai = _FakeAdvice(() async => 'En comida.');
    await open(tester, advice: ai);
    await tester.tap(find.text('¿En qué gasto más?'));
    await tester.pumpAndSettle();
    expect(find.text('En comida.'), findsOneWidget);
  });

  testWidgets('says so when the price is in another currency', (tester) async {
    await open(tester);
    await ask(tester, r'Un juego de $60');
    expect(find.text('No sé'), findsOneWidget);
  });

  testWidgets('without accounts it still talks, with no verdicts', (
    tester,
  ) async {
    final ai = _FakeAdvice(() async => 'Aún no tienes hábitos.');
    await open(tester, empty: true, advice: ai);
    await ask(tester, '¿Cómo van mis hábitos?');
    expect(find.text('Aún no tienes hábitos.'), findsOneWidget);
    await ask(tester, 'Un carro de L 900,000');
    expect(find.byKey(const Key('advisor.details')), findsNothing);
    expect(
      ai.asked.last.facts,
      contains(startsWith('Aviso: no tiene cuentas de débito')),
    );
  });

  testWidgets('knows the habits and the rewards, not the weight', (
    tester,
  ) async {
    final ai = _FakeAdvice(() async => 'Vas bien.');
    await open(tester, advice: ai);
    await ask(tester, 'Un carro de L 900,000');
    await ask(tester, '¿Cómo van mis hábitos?');
    final facts = ai.asked.last.facts;
    expect(facts, contains(startsWith('Hábito Tomar agua: ')));
    expect(facts, contains('Recompensa Café con postre: 150 XP, le alcanza'));
    expect(
      facts,
      contains('Recompensa Noche de cine: 800 XP, le faltan 300 XP'),
    );
    expect(facts.where((f) => f.contains('900,000')), isEmpty);
    expect(facts.where((f) => RegExp(r'\d (lb|kg)').hasMatch(f)), isEmpty);
    expect(facts.length, lessThanOrEqualTo(90));
    expect(facts.every((f) => f.length <= 200), isTrue);
  });

  testWidgets('adds the explanation and follows the conversation', (
    tester,
  ) async {
    final ai = _FakeAdvice(() async => 'No te conviene todavía.');
    await open(tester, advice: ai);
    await ask(tester, 'Un carro de L 900,000');
    expect(find.text('No te conviene todavía.'), findsOneWidget);
    expect(ai.asked.single.facts, contains('Precio: L900,000.00'));

    ai.reply = () async => 'Con más ahorro, sí.';
    await ask(tester, '¿Y si mejor no?');
    expect(find.text('Con más ahorro, sí.'), findsOneWidget);
    expect(ai.asked.last.history.single, (
      question: 'Un carro de L 900,000',
      answer: 'No te conviene todavía.',
    ));
    expect(ai.asked.last.facts, contains('Precio: L900,000.00'));
  });

  testWidgets('greets, keeps the last answer in view and starts over', (
    tester,
  ) async {
    await open(tester, advice: _FakeAdvice(() async => 'Explicado.'));
    expect(find.text('¿En qué te ayudo?'), findsOneWidget);
    for (var i = 1; i <= 6; i++) {
      await ask(tester, 'Compra $i de L ${i}00');
    }
    expect(find.text('¿En qué te ayudo?'), findsNothing);
    final last = tester.getRect(find.text('Compra 6 de L 600'));
    final field = tester.getRect(find.byKey(const Key('advisor.question')));
    expect(last.bottom, lessThan(field.top));
    expect(last.top, greaterThan(0));

    await tester.tap(find.byKey(const Key('advisor.new')));
    await tester.pumpAndSettle();
    expect(find.text('¿En qué te ayudo?'), findsOneWidget);
  });

  testWidgets('the keyboard sends the question', (tester) async {
    await open(tester);
    await tester.enterText(
      find.byKey(const Key('advisor.question')),
      'Un café de L 50',
    );
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('advisor.details')), findsOneWidget);
  });

  testWidgets('sends no account numbers or names', (tester) async {
    final ai = _FakeAdvice(() async => 'Ok');
    await open(tester, advice: ai);
    await ask(tester, 'Un café de L 50');
    final sent = ai.asked.single.facts.join('\n');
    for (final private in ['Angel', '1234', '5030', 'Visa', 'BAC']) {
      expect(sent, isNot(contains(private)));
    }
  });

  testWidgets('without the AI the verdict stays', (tester) async {
    await open(tester);
    await ask(tester, 'Un carro de L 900,000');
    expect(find.text('No'), findsOneWidget);
    await ask(tester, '¿Y si espero?');
    expect(find.textContaining('No pude conectar'), findsOneWidget);
  });

  testWidgets('says when the daily questions ran out', (tester) async {
    await open(
      tester,
      advice: _FakeAdvice(() => Future.error(const AdviceLimitReached())),
    );
    await ask(tester, 'Un carro de L 900,000');
    expect(find.text('No'), findsOneWidget);
    expect(find.textContaining('Ya usaste las preguntas'), findsOneWidget);
  });

  test('amounts in the explanation can be hidden', () {
    expect(
      maskAmounts(r'Tienes L1,200.50, 500 lempiras y $60 en 31 días.'),
      r'Tienes L ••••, L •••• lempiras y $ •••• en 31 días.',
    );
    expect(
      maskAmounts('Tienes 1,250 XP y 1,250,000 XP, y ahorraste 1,250.'),
      'Tienes 1,250 XP y 1,250,000 XP, y ahorraste L ••••.',
    );
  });
}
