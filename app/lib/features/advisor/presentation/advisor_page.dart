import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/advisor/domain/purchase_check.dart';
import 'package:ordo/features/advisor/presentation/advisor_providers.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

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

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  void _ask() {
    final text = _question.text.trim();
    final outlook = ref.read(moneyOutlookProvider).value;
    if (text.isEmpty || outlook == null) return;
    unawaited(ref.read(advisorProvider.notifier).ask(text, outlook));
    _question.clear();
  }

  void _retry() {
    ref
      ..invalidate(accountsProvider)
      ..invalidate(recentMovementsProvider)
      ..invalidate(recurringProvider)
      ..invalidate(goalsProvider)
      ..invalidate(budgetsProvider)
      ..invalidate(categoriesProvider)
      ..invalidate(thisMonthMovementsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final outlook = ref.watch(moneyOutlookProvider);
    final turns = ref.watch(advisorProvider);
    return ShellPage(
      title: '¿Puedo comprarlo?',
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: switch (outlook) {
              AsyncError() => StateView.error(
                title: 'No se pudieron cargar tus datos',
                onRetry: _retry,
              ),
              AsyncData(:final value)
                  when value.gaps.contains(DataGap.noSpendableAccount) =>
                StateView.empty(
                  icon: Icons.account_balance_outlined,
                  title: 'Agrega una cuenta de débito o efectivo',
                  detail:
                      'Ordo responde según el dinero que tienes para '
                      'gastar. El ahorro no cuenta.',
                  actionLabel: 'Ir a Cuentas',
                  onAction: () => context.go(AppRoutes.accounts),
                ),
              AsyncData() => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const Key('advisor.question'),
                    controller: _question,
                    maxLength: maxQuestionLength,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _ask(),
                    decoration: InputDecoration(
                      labelText: 'Qué quieres comprar y cuánto cuesta',
                      hintText: 'Unos audífonos de L 1,200',
                      counterText: '',
                      suffixIcon: IconButton(
                        key: const Key('advisor.ask'),
                        tooltip: 'Preguntar',
                        icon: Icon(
                          Icons.send_rounded,
                          color: OrdoColors.accent,
                        ),
                        onPressed: _ask,
                      ),
                    ),
                  ),
                  for (final t in turns) ...[
                    const SizedBox(height: OrdoSpace.sm),
                    _Answer(key: ValueKey(t.id), turn: t),
                  ],
                ],
              ),
              _ => const SkeletonList(rows: 3),
            },
          ),
        ),
      ],
    );
  }
}

class _Answer extends ConsumerWidget {
  const _Answer({required this.turn, super.key});

  final AdvisorTurn turn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context).textTheme;
    final hidden = ref.watch(hideAmountsProvider);
    String money(Money m) => masked(
      m.format(locale: 'es_419'),
      hidden: hidden,
      symbol: m.currency.symbol,
    );
    final check = turn.check;
    // A follow-up is only the AI's: without it, ask for a price.
    final silent =
        turn.state == AdviceState.limit ||
        turn.state == AdviceState.unavailable;
    if (turn.followUp && check != null && !silent) {
      return GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(turn.question, style: theme.bodySmall),
            const SizedBox(height: OrdoSpace.xs),
            _Advice(turn: turn, hidden: hidden),
          ],
        ),
      );
    }
    if (check == null || turn.followUp) {
      return GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(turn.question, style: theme.bodySmall),
            const SizedBox(height: OrdoSpace.xs),
            Text('¿Cuánto cuesta?', style: theme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Pregunta otra vez con un solo precio, por ejemplo L 1,200.',
              style: theme.bodyMedium,
            ),
            if (turn.state == AdviceState.limit) ...[
              const SizedBox(height: OrdoSpace.xs),
              _Advice(turn: turn, hidden: hidden),
            ],
          ],
        ),
      );
    }
    final o = check.outlook;
    final (icon, color, title) = switch (check.verdict) {
      Verdict.yes => (Icons.check_circle_outline, OrdoColors.income, 'Sí'),
      Verdict.wait => (Icons.schedule, OrdoColors.warning, 'Mejor espera'),
      Verdict.no => (Icons.cancel_outlined, OrdoColors.expense, 'No'),
      Verdict.unknown => (Icons.help_outline, OrdoColors.textMuted, 'No sé'),
    };
    final gaps = [for (final g in o.gaps) ?_gapText(g)];
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(turn.question, style: theme.bodySmall),
          const SizedBox(height: OrdoSpace.xs),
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
          if (check.verdict != Verdict.unknown) ...[
            const SizedBox(height: OrdoSpace.xs),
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
        ],
      ),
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
        'Ya usaste las preguntas a la IA de hoy. Ordo sigue calculando si te '
        'alcanza.',
        style: theme.bodySmall,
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
  final most = c.canSpend.minorUnits > 0
      ? 'Hoy puedes gastar hasta ${money(c.canSpend)} sin descuidar tus pagos.'
      : 'Lo que tienes hoy ya está comprometido con tus pagos.';
  return switch (c.verdict) {
    Verdict.yes =>
      'Después de comprarlo te sobran ${money(c.leftAfter)}, con tus pagos '
          'y tu gasto habitual cubiertos.',
    Verdict.wait when c.touchesGoals =>
      'Te alcanza, pero usarías dinero que tus metas necesitan este mes.',
    Verdict.wait =>
      '$most Te alcanza a partir del '
          '${DateFormat("d 'de' MMMM", 'es').format(c.waitUntil!)}, cuando '
          'recibas tu ingreso.',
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
