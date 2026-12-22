import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/shell.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/advisor/domain/purchase_check.dart';
import 'package:ordo/features/advisor/presentation/advisor_providers.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/reports/presentation/report_providers.dart';

/// Longest question; the backend enforces the same.
const int maxQuestionLength = 300;

/// "Can I buy this?", answered from the user's own numbers.
class AdvisorPage extends ConsumerStatefulWidget {
  const AdvisorPage({super.key});

  @override
  ConsumerState<AdvisorPage> createState() => _AdvisorPageState();
}

class _AdvisorPageState extends ConsumerState<AdvisorPage> {
  final _question = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();

  /// Keeps the field as it moves from the center to the bottom.
  final GlobalKey _composer = GlobalKey();

  @override
  void dispose() {
    _question.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _ask([String? suggestion]) {
    final text = suggestion ?? _question.text.trim();
    final picture = ref.read(moneyPictureProvider).value;
    if (text.isEmpty || picture == null) return;
    unawaited(ref.read(advisorProvider.notifier).ask(text, picture));
    _question.clear();
    // On phones the keyboard would cover the answer.
    if (!_wide) _focus.unfocus();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  bool get _wide => MediaQuery.sizeOf(context).width >= wideLayout;

  void _retry() {
    ref
      ..invalidate(accountsProvider)
      ..invalidate(recentMovementsProvider)
      ..invalidate(recurringProvider)
      ..invalidate(goalsProvider)
      ..invalidate(budgetsProvider)
      ..invalidate(categoriesProvider)
      ..invalidate(thisMonthMovementsProvider)
      ..invalidate(reportMovementsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final picture = ref.watch(moneyPictureProvider);
    final turns = ref.watch(advisorProvider);
    final side = _wide ? OrdoSpace.lg : 20.0;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            side,
            _wide ? OrdoSpace.lg : OrdoSpace.sm,
            side,
            OrdoSpace.xs,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text('Chat', style: theme.headlineMedium),
                    ),
                  ),
                  // Same height with and without the button.
                  const SizedBox(height: 48),
                  if (turns.isNotEmpty)
                    IconButton(
                      key: const Key('advisor.new'),
                      tooltip: 'Nueva conversación',
                      icon: const Icon(Icons.edit_square),
                      onPressed: ref.read(advisorProvider.notifier).clear,
                    ),
                ],
              ),
              const SizedBox(height: OrdoSpace.sm),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: switch (picture) {
                      AsyncError() => StateView.error(
                        title: 'No se pudieron cargar tus datos',
                        onRetry: _retry,
                      ),
                      AsyncData(:final value)
                          when value.outlook.gaps.contains(
                            DataGap.noSpendableAccount,
                          ) =>
                        StateView.empty(
                          icon: Icons.account_balance_outlined,
                          title: 'Agrega una cuenta de débito o efectivo',
                          detail:
                              'Ordo responde según el dinero que tienes para '
                              'gastar. El ahorro no cuenta.',
                          actionLabel: 'Ir a Cuentas',
                          onAction: () => context.go(AppRoutes.accounts),
                        ),
                      AsyncData() when turns.isEmpty => _welcome(theme),
                      AsyncData() => _conversation(turns),
                      _ => const Align(
                        alignment: Alignment.topCenter,
                        child: SkeletonList(rows: 3),
                      ),
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _welcome(TextTheme theme) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '¿En qué te ayudo?',
          textAlign: TextAlign.center,
          style: theme.headlineSmall,
        ),
        const SizedBox(height: OrdoSpace.md),
        _field(),
        const SizedBox(height: OrdoSpace.md),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: OrdoSpace.xs,
          runSpacing: OrdoSpace.xs,
          children: [
            for (final q in const [
              '¿Cuánto ahorré este mes?',
              '¿En qué gasto más?',
              '¿Puedo comprar algo de L 1,200?',
            ])
              OutlinedButton(onPressed: () => _ask(q), child: Text(q)),
          ],
        ),
      ],
    ),
  );

  Widget _conversation(List<AdvisorTurn> turns) => Column(
    children: [
      Expanded(
        child: Align(
          alignment: Alignment.topCenter,
          // Starts at the top and, once full, stays at the last answer.
          child: ListView.separated(
            controller: _scroll,
            reverse: true,
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: OrdoSpace.md),
            itemCount: turns.length,
            separatorBuilder: (_, _) => const SizedBox(height: OrdoSpace.lg),
            itemBuilder: (_, i) => _Turn(
              key: ValueKey(turns[i].id),
              turn: turns[i],
            ),
          ),
        ),
      ),
      _field(),
    ],
  );

  Widget _field() => _Composer(
    key: _composer,
    controller: _question,
    focusNode: _focus,
    onSend: _ask,
  );
}

/// The question's field with its round send button.
class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.onSend,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(OrdoRadius.lg),
      borderSide: BorderSide(color: color),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const Key('advisor.question'),
          controller: controller,
          focusNode: focusNode,
          maxLength: maxQuestionLength,
          minLines: 1,
          maxLines: 5,
          // Not multiline, so Enter sends.
          keyboardType: TextInputType.text,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.send,
          // Sending decides what happens to the focus.
          onEditingComplete: () {},
          onSubmitted: (_) => onSend(),
          decoration: InputDecoration(
            hintText: 'Pregunta por tu dinero',
            hintStyle: theme.bodyMedium?.copyWith(color: OrdoColors.textMuted),
            counterText: '',
            fillColor: OrdoColors.card,
            contentPadding: const EdgeInsets.fromLTRB(20, 18, 8, 18),
            enabledBorder: border(OrdoColors.glassBorder),
            focusedBorder: border(OrdoColors.accent),
            suffixIconConstraints: const BoxConstraints(),
            suffixIcon: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: ListenableBuilder(
                listenable: controller,
                builder: (_, _) => IconButton.filled(
                  key: const Key('advisor.ask'),
                  tooltip: 'Preguntar',
                  style: IconButton.styleFrom(
                    backgroundColor: OrdoColors.accent,
                    foregroundColor: OrdoColors.onAccent,
                    disabledBackgroundColor: OrdoColors.glassStrong,
                    disabledForegroundColor: OrdoColors.textMuted,
                    fixedSize: const Size.square(44),
                    visualDensity: VisualDensity.standard,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.arrow_upward_rounded),
                  onPressed: controller.text.trim().isEmpty ? null : onSend,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: OrdoSpace.xs),
        Text(
          'La IA puede equivocarse. Si una compra te alcanza lo calcula Ordo.',
          textAlign: TextAlign.center,
          style: theme.bodySmall,
        ),
      ],
    );
  }
}

/// A question in its bubble and, below, the answer.
class _Turn extends StatelessWidget {
  const _Turn({required this.turn, super.key});

  final AdvisorTurn turn;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 48),
        child: Align(
          alignment: Alignment.centerRight,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: OrdoColors.accent,
              borderRadius: BorderRadius.circular(OrdoRadius.lg),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(
                turn.question,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: OrdoColors.onAccent,
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: OrdoSpace.md),
      _Answer(turn: turn),
    ],
  );
}

class _Answer extends ConsumerStatefulWidget {
  const _Answer({required this.turn});

  final AdvisorTurn turn;

  @override
  ConsumerState<_Answer> createState() => _AnswerState();
}

class _AnswerState extends ConsumerState<_Answer> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final turn = widget.turn;
    final theme = Theme.of(context).textTheme;
    final hidden = ref.watch(hideAmountsProvider);
    String money(Money m) => masked(
      m.format(locale: 'es_419'),
      hidden: hidden,
      symbol: m.currency.symbol,
    );
    final check = turn.check;
    // Without a verdict of its own, the answer is only the AI's.
    if (check == null || turn.followUp) {
      return _Advice(turn: turn, hidden: hidden);
    }
    final o = check.outlook;
    final (icon, color, title) = switch (check.verdict) {
      Verdict.yes => (Icons.check_circle_outline, OrdoColors.income, 'Sí'),
      Verdict.wait => (Icons.schedule, OrdoColors.warning, 'Mejor espera'),
      Verdict.no => (Icons.cancel_outlined, OrdoColors.expense, 'No'),
      Verdict.unknown => (Icons.help_outline, OrdoColors.textMuted, 'No sé'),
    };
    final gaps = [for (final g in o.gaps) ?_gapText(g)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: OrdoSpace.xs),
            Expanded(
              child: Text(
                title,
                style: theme.titleLarge?.copyWith(color: color),
              ),
            ),
          ],
        ),
        const SizedBox(height: OrdoSpace.xs),
        Text(reasonText(check, money), style: theme.bodyMedium),
        if (turn.state != AdviceState.unavailable) ...[
          const SizedBox(height: OrdoSpace.xs),
          _Advice(turn: turn, hidden: hidden),
        ],
        for (final g in gaps)
          Padding(
            padding: const EdgeInsets.only(top: OrdoSpace.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 16,
                  color: OrdoColors.warning,
                ),
                const SizedBox(width: OrdoSpace.xs),
                Expanded(child: Text(g, style: theme.bodySmall)),
              ],
            ),
          ),
        // The rows add up the next month, not a later date.
        if (check.verdict != Verdict.unknown && check.on == null) ...[
          const SizedBox(height: OrdoSpace.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('advisor.details'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
              onPressed: () => setState(() => _open = !_open),
              iconAlignment: IconAlignment.end,
              icon: Icon(_open ? Icons.expand_less : Icons.expand_more),
              label: Text(_open ? 'Ocultar el cálculo' : 'Ver el cálculo'),
            ),
          ),
          if (_open)
            for (final (label, amount) in [
              ('Débito y efectivo', o.available),
              if (!o.pendingExpenses.isZero)
                ('Gastos por revisar', -o.pendingExpenses),
              ('Pagos en $advisorDays días', -o.committed),
              ('Gasto habitual al mes', -o.everydayPerMonth),
              if (!o.expectedIncome.isZero)
                ('Ingresos esperados', o.expectedIncome),
              if (!o.goalsPerMonth.isZero)
                ('Tus metas al mes', -o.goalsPerMonth),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(child: Text(label, style: theme.bodySmall)),
                    Text(money(amount), style: theme.bodySmall),
                  ],
                ),
              ),
        ],
      ],
    );
  }
}

/// The AI's explanation, marked as such, or why there is none.
class _Advice extends StatelessWidget {
  const _Advice({required this.turn, required this.hidden});

  final AdvisorTurn turn;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    if (turn.state == AdviceState.loading) {
      return const SkeletonPulse(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Skeleton(),
            SizedBox(height: 8),
            Skeleton(width: 180),
          ],
        ),
      );
    }
    final advice = turn.advice;
    if (advice == null) {
      return Text(
        turn.state == AdviceState.limit
            ? 'Ya usaste las preguntas a la IA de hoy. Si me das un precio, '
                  'te sigo diciendo si te alcanza.'
            : 'No pude conectar con la IA. Intenta de nuevo, o dame un precio '
                  'y te digo si te alcanza.',
        style: theme.bodyMedium,
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Tooltip(
          message: 'Explicado por una IA',
          child: Icon(Icons.auto_awesome, size: 16, color: OrdoColors.accent),
        ),
        const SizedBox(width: OrdoSpace.xs),
        Expanded(
          child: Text(
            hidden ? maskAmounts(advice) : advice,
            style: theme.bodyMedium,
          ),
        ),
      ],
    );
  }
}

/// [text] with every amount hidden.
String maskAmounts(String text) => text.replaceAllMapped(
  RegExp(
    r'(?:(?:\bL(?:ps?)?\.?|\$)\s*)?\d{1,3}(?:,\d{3})+(?:\.\d+)?|'
    r'(?:\bL(?:ps?)?\.?|\$)\s*\d+(?:\.\d+)?|'
    r'\d+(?:\.\d+)?(?=\s*(?:lempiras|d[oó]lares|mil\b))',
  ),
  (m) => m[0]!.startsWith(r'$') ? r'$ ••••' : 'L ••••',
);

/// Why the answer is what it is, in one or two sentences.
String reasonText(PurchaseCheck c, String Function(Money) money) {
  final day = c.on == null
      ? 'Hoy'
      : "El ${DateFormat("d 'de' MMMM 'de' y", 'es').format(c.on!)}";
  final most = c.canSpend.minorUnits <= 0
      ? c.on == null
            ? 'Lo que tienes hoy ya está comprometido con tus pagos.'
            : '$day tu dinero ya estaría comprometido con tus pagos.'
      : '$day ${c.on == null ? 'puedes' : 'podrías'} gastar hasta '
            '${money(c.canSpend)} sin descuidar tus pagos.';
  return switch (c.verdict) {
    Verdict.yes when c.on != null =>
      '$most Después de comprarlo te sobrarían ${money(c.leftAfter)}.',
    Verdict.yes =>
      'Después de comprarlo te sobran ${money(c.leftAfter)}, con tus pagos '
          'y tu gasto habitual cubiertos.',
    Verdict.wait when c.touchesGoals =>
      'Te alcanza, pero usarías dinero que tus metas necesitan este mes.',
    Verdict.wait =>
      '$most Te alcanza a partir del '
          '${DateFormat("d 'de' MMMM", 'es').format(c.waitUntil!)}, cuando '
          'recibas tu ingreso.',
    Verdict.no when c.reachedIn != null =>
      '$most A tu ritmo normal, lo juntas en '
          '${DateFormat("MMMM 'de' y", 'es').format(c.reachedIn!)}.',
    Verdict.no => most,
    Verdict.unknown =>
      'Tus cuentas están en ${c.outlook.currency.code}. Pregunta con el '
          'precio en esa moneda.',
  };
}

String? _gapText(DataGap g) => switch (g) {
  // The page asks for an account instead.
  DataGap.noSpendableAccount => null,
  DataGap.otherCurrency => 'Tienes pagos en otra moneda que no están sumados.',
  DataGap.balanceNotSet =>
    'Hay cuentas sin saldo inicial, así que lo disponible puede no ser exacto.',
  DataGap.pendingReview =>
    'Tienes movimientos por revisar. Los gastos ya están restados.',
  DataGap.stale =>
    'No hay movimientos en la última semana. Revisa que tus saldos estén '
        'al día.',
  DataGap.noRecurringIncome =>
    'No tienes un ingreso fijo registrado, así que no cuento con tu próximo '
        'pago.',
  DataGap.noSpendingHistory =>
    'Aún no hay gastos suficientes para calcular tu gasto habitual.',
};
