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
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/planning/domain/payday_plan.dart';
import 'package:ordo/features/planning/presentation/payday_providers.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

String _day(DateTime d) => DateFormat("d 'de' MMMM", 'es').format(d);

String _money(BuildContext context, int minor) =>
    moneyText(context, Money(minor.abs(), Currency.hnl));

/// Shares the salary out step by step: the card, what is due before the next
/// one, what is spent without the card, and the rest to the savings.
class PaydayPage extends ConsumerWidget {
  const PaydayPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(paydayPlanProvider);
    final loading = !ref.watch(recurringProvider).hasValue;
    return ShellPage(
      title: 'Día de pago',
      amounts: true,
      subtitle: plan == null
          ? null
          : plan.expected
          ? 'Así se repartiría tu salario del ${_day(plan.payday)}, con lo '
                'que debes hoy'
          : 'Reparte tu salario del ${_day(plan.payday)} en orden',
      children: [
        if (loading)
          const SkeletonList()
        else if (plan == null)
          StateView.empty(
            icon: Icons.payments_outlined,
            title: 'Dile a Ordo cuánto ganas',
            detail:
                'Agrega tu salario en Pagos fijos, con el día en que llega. '
                'Con eso te ayuda a repartirlo.',
            actionLabel: 'Ir a Pagos fijos',
            onAction: () => context.go(AppRoutes.recurring),
          )
        else ...[
          _Shares(plan: plan),
          const SizedBox(height: OrdoSpace.md),
          ..._steps(context, plan),
        ],
      ],
    );
  }

  List<Widget> _steps(BuildContext context, PaydayPlan plan) {
    // Only the first thing left to do stands out.
    final paying = !plan.expected && !plan.cardsDone;
    final saving = !plan.expected && plan.cardsDone && !plan.savingDone;
    final short = plan.toSave < 0;
    final savings = plan.savings;
    var n = 0;
    final steps = [
      if (plan.cards.isNotEmpty)
        _Step(
          key: const Key('payday.cards'),
          number: ++n,
          title: 'Paga tu tarjeta',
          amount: plan.cardsOwed,
          done: !plan.expected && plan.cardsDone,
          detail: plan.expected
              ? 'Es lo que debes hoy; subirá con lo que compres antes.'
              : plan.cardsDone
              ? 'Pagada. Lo que compres ahora es del próximo mes.'
              : 'Primero esto: así no pagas intereses.',
          children: [
            for (final (i, c) in plan.cards.indexed)
              if (plan.cards.length > 1 || c.left > 0)
                ListRow(
                  title: c.account.name,
                  subtitle: c.paid > 0 && c.left > 0
                      ? 'Faltan ${_money(context, c.left)}'
                      : null,
                  trailing: plan.expected
                      ? Text(_money(context, c.owed))
                      : c.left == 0
                      ? const Text('Pagada')
                      : _PayButton(
                          key: Key('payday.pay.${c.account.id}'),
                          label: 'Pagar',
                          filled:
                              paying &&
                              !plan.cards.take(i).any((x) => x.left > 0),
                          onPressed: () => unawaited(
                            showAddTransactionSheet(
                              context,
                              transferTo: c.account.id,
                              amount: Money(c.left, Currency.hnl),
                            ),
                          ),
                        ),
                ),
          ],
        ),
      if (plan.bills.isNotEmpty)
        _Step(
          key: const Key('payday.bills'),
          number: ++n,
          title: 'Aparta para tus pagos',
          amount: plan.billsTotal,
          done: plan.bills.every((b) => b.paid),
          detail:
              'Préstamos y pagos fijos que no van a la tarjeta, hasta tu '
              'próximo salario. Déjalos en tu cuenta.',
          children: [
            for (final b in plan.bills)
              ListRow(
                title: b.name,
                subtitle: b.paid ? 'Pagado' : _day(b.due),
                subtitleColor: b.paid ? OrdoColors.income : null,
                trailing: Text(_money(context, b.amount)),
              ),
          ],
        ),
      if (plan.offCard > 0)
        _Step(
          key: const Key('payday.offCard'),
          number: ++n,
          title: 'Deja para gastos sin tarjeta',
          amount: plan.offCard,
          detail: 'Lo que sueles gastar al mes en efectivo o con débito.',
        ),
      _Step(
        key: const Key('payday.save'),
        number: ++n,
        title: short ? 'Este mes no alcanza' : 'Guarda el resto',
        amount: plan.toSave,
        problem: short,
        done: !plan.expected && !short && plan.savingDone,
        detail: short
            ? 'Te falta esto para cubrir lo de arriba. Baja lo que puedas de '
                  'los gastos sin tarjeta antes de tocar tus ahorros.'
            : plan.saved > 0
            ? 'Ya guardaste ${_money(context, plan.saved)}.'
            : savings == null
            ? 'No lo gastes. Es más fácil si lo pasas a una cuenta aparte: '
                  'agrégala en Cuentas.'
            : 'En ${savings.name}, antes de empezar a gastar.',
        children: [
          if (!plan.expected && !short && !plan.savingDone && savings != null)
            Align(
              alignment: Alignment.centerRight,
              child: _PayButton(
                key: const Key('payday.save.go'),
                label: 'Guardar',
                filled: saving,
                onPressed: () => unawaited(
                  showAddTransactionSheet(
                    context,
                    transferTo: savings.id,
                    amount: Money(plan.saveLeft, Currency.hnl),
                  ),
                ),
              ),
            ),
        ],
      ),
    ];
    return [
      for (final (i, s) in steps.indexed) ...[
        if (i > 0) const SizedBox(height: OrdoSpace.sm),
        s,
      ],
    ];
  }
}

class _PayButton extends StatelessWidget {
  const _PayButton({
    required this.label,
    required this.filled,
    required this.onPressed,
    super.key,
  });

  final String label;
  final bool filled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => filled
      ? FilledButton(onPressed: onPressed, child: Text(label))
      : TextButton(onPressed: onPressed, child: Text(label));
}

/// The whole salary as one bar, with what each part takes.
class _Shares extends StatelessWidget {
  const _Shares({required this.plan});

  final PaydayPlan plan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final parts = [
      ('Tarjeta', plan.cardsOwed, OrdoColors.lavender),
      ('Pagos', plan.billsTotal, OrdoColors.peach),
      ('Sin tarjeta', plan.offCard, OrdoColors.sky),
      ('Para guardar', plan.toSave, OrdoColors.income),
    ].where((p) => p.$2 > 0).toList();
    return GlassCard(
      key: const Key('payday.shares'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            plan.expected ? 'Salario esperado' : 'Recibiste',
            style: theme.bodySmall,
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _money(context, plan.salary),
              style: sora(32, FontWeight.w700, ls: -0.8),
            ),
          ),
          const SizedBox(height: 14),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(OrdoRadius.full),
              child: SizedBox(
                height: 12,
                child: Row(
                  spacing: 2,
                  children: [
                    for (final (_, minor, color) in parts)
                      Expanded(
                        flex: (minor * 1000 ~/ plan.salary).clamp(1, 1000),
                        child: ColoredBox(
                          color: color,
                          child: const SizedBox.expand(),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              for (final (label, minor, color) in parts)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '$label  ${_money(context, minor)}',
                        style: theme.bodySmall,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.title,
    required this.amount,
    required this.detail,
    this.done = false,
    this.problem = false,
    this.children = const [],
    super.key,
  });

  final int number;
  final String title;
  final int amount;
  final String detail;
  final bool done;
  final bool problem;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final color = problem
        ? OrdoColors.expense
        : done
        ? OrdoColors.income
        : OrdoColors.accent;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                label: done ? 'Paso $number, hecho' : 'Paso $number',
                excludeSemantics: true,
                child: Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: done
                      ? Icon(Icons.check, size: 18, color: color)
                      : problem
                      ? Icon(Icons.priority_high, size: 18, color: color)
                      : Text(
                          '$number',
                          textScaler: TextScaler.noScaling,
                          style: sora(
                            14,
                            FontWeight.w700,
                          ).copyWith(color: color),
                        ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.titleSmall),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _money(context, amount),
                        style: sora(
                          22,
                          FontWeight.w700,
                          ls: -0.4,
                        ).copyWith(color: problem ? color : null),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(detail, style: theme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          if (children.isNotEmpty) ...[
            const SizedBox(height: 8),
            RowGroup(children: children),
          ],
        ],
      ),
    );
  }
}

/// On Inicio while the salary is still to be shared out, and the days before
/// it comes.
class PaydayCardLink extends ConsumerWidget {
  const PaydayCardLink({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(paydayPlanProvider);
    if (plan == null) return const SizedBox.shrink();
    final days = daysBetween(DateTime.now(), plan.payday);
    if (plan.expected ? days > paydaySoonDays : plan.stepsLeft == 0) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: OrdoSpace.md),
      child: GlassCard(
        key: const Key('home.payday'),
        tint: OrdoColors.income,
        padding: const EdgeInsets.all(18),
        onTap: () => context.go(AppRoutes.payday),
        child: Row(
          children: [
            IconTile(Icons.payments_outlined, color: OrdoColors.income),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    !plan.expected
                        ? 'Reparte tu salario'
                        : days <= 0
                        ? 'Hoy llega tu salario'
                        : days == 1
                        ? 'Mañana llega tu salario'
                        : 'Tu salario llega en $days días',
                    style: theme.titleSmall,
                  ),
                  Text(
                    plan.expected
                        ? 'Mira cómo repartirlo.'
                        : !plan.cardsDone
                        ? 'Empieza por la tarjeta: '
                              '${_money(context, plan.cardsLeft)}.'
                        : 'Te falta guardar '
                              '${_money(context, plan.saveLeft)}.',
                    style: theme.bodySmall,
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: OrdoColors.textMuted),
          ],
        ),
      ),
    );
  }
}
