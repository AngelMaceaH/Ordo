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
    await tester.tap(find.byKey(const Key('advisor.ask')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('answers with a verdict and what it is based on', (tester) async {
    await open(tester);
    await ask(tester, 'Un carro de L 900,000');
    expect(find.text('No'), findsOneWidget);
    expect(find.text('Débito y efectivo'), findsOneWidget);
    // The sample has captures to review.
    expect(find.textContaining('por revisar'), findsWidgets);
  });

  testWidgets('asks for the price when there is none', (tester) async {
    await open(tester);
    await ask(tester, 'Unos tenis');
    expect(find.text('¿Cuánto cuesta?'), findsOneWidget);
  });

  testWidgets('says so when the price is in another currency', (tester) async {
    await open(tester);
    await ask(tester, r'Un juego de $60');
    expect(find.text('No sé'), findsOneWidget);
  });

  testWidgets('asks for an account when there is none', (tester) async {
    await open(tester, empty: true);
    expect(find.text('Ir a Cuentas'), findsOneWidget);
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
    await ask(tester, '¿Y si espero un año?');
    expect(find.text('Con más ahorro, sí.'), findsOneWidget);
    expect(ai.asked.last.history.single, (
      question: 'Un carro de L 900,000',
      answer: 'No te conviene todavía.',
    ));
    expect(ai.asked.last.facts, contains('Precio: L900,000.00'));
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
    expect(find.text('¿Cuánto cuesta?'), findsOneWidget);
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
  });
}
