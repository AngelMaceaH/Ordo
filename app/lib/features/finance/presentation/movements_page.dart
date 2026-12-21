import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/stat_tile.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/finance/domain/movement_filter.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';

const String _moneyLocale = 'es_419';

/// Ready-made date ranges of the movements page.
enum RangePreset {
  thisMonth('Este mes'),
  lastMonth('Mes pasado'),
  last90('Últimos 90 días'),
  thisYear('Este año'),
  all('Todo'),
  custom('Personalizado');

  const RangePreset(this.label);

  final String label;
}

/// Dates the movements page loads: from [from] (inclusive) to [to]
/// (exclusive).
final class MovementRange {
  const MovementRange(this.preset, this.from, this.to);

  factory MovementRange.of(RangePreset preset, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    return switch (preset) {
      RangePreset.thisMonth || RangePreset.custom => MovementRange(
        RangePreset.thisMonth,
        DateTime(now.year, now.month),
        DateTime(now.year, now.month + 1),
      ),
      RangePreset.lastMonth => MovementRange(
        preset,
        DateTime(now.year, now.month - 1),
        DateTime(now.year, now.month),
      ),
      RangePreset.last90 => MovementRange(
        preset,
        today.subtract(const Duration(days: 89)),
        tomorrow,
      ),
      RangePreset.thisYear => MovementRange(
        preset,
        DateTime(now.year),
        DateTime(now.year + 1),
      ),
      RangePreset.all => MovementRange(preset, DateTime(1970), DateTime(9999)),
    };
  }

  final RangePreset preset;
  final DateTime from;
  final DateTime to;

  /// "1 dic – 31 dic 2026", or the preset's name for "Todo".
  String get label {
    if (preset == RangePreset.all) return preset.label;
    final last = to.subtract(const Duration(days: 1));
    final f = DateFormat('d MMM', 'es');
    final y = DateFormat('d MMM y', 'es');
    return from.year == last.year
        ? '${f.format(from)} – ${y.format(last)}'
        : '${y.format(from)} – ${y.format(last)}';
  }
}

final class MovementRangeNotifier extends Notifier<MovementRange> {
  @override
  MovementRange build() =>
      MovementRange.of(RangePreset.thisMonth, DateTime.now());

  void preset(RangePreset p) => state = MovementRange.of(p, DateTime.now());

  /// Both days included.
  void custom(DateTimeRange r) => state = MovementRange(
    RangePreset.custom,
    DateTime(r.start.year, r.start.month, r.start.day),
    DateTime(r.end.year, r.end.month, r.end.day + 1),
  );
}

final movementRangeProvider =
    NotifierProvider<MovementRangeNotifier, MovementRange>(
      MovementRangeNotifier.new,
    );

final class MovementFilterNotifier extends Notifier<MovementFilter> {
  @override
  MovementFilter build() => const MovementFilter();

  void update(MovementFilter Function(MovementFilter) change) =>
      state = change(state);

  void reset() => state = const MovementFilter();
}

final movementFilterProvider =
    NotifierProvider<MovementFilterNotifier, MovementFilter>(
      MovementFilterNotifier.new,
    );

/// Confirmed movements of the chosen range.
final _rangeMovementsProvider = StreamProvider<List<Transaction>>((ref) {
  final range = ref.watch(movementRangeProvider);
  return ref
      .watch(transactionRepositoryProvider)
      .watchRange(from: range.from, to: range.to)
      .map(
        (txs) =>
            txs.where((t) => t.status == TransactionStatus.confirmed).toList(),
      );
});

/// Movements of the chosen range that pass the filter, in its order.
final filteredMovementsProvider = Provider<AsyncValue<List<Transaction>>>((
  ref,
) {
  final filter = ref.watch(movementFilterProvider);
  final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
  final names = {for (final a in accounts) a.id: a.name};
  return ref
      .watch(_rangeMovementsProvider)
      .whenData((txs) => applyMovementFilter(txs, filter, accountNames: names));
});

/// Every movement, with search, filters, sorting and totals.
class MovementsPage extends ConsumerWidget {
  const MovementsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final movements = ref.watch(filteredMovementsProvider);
    final range = ref.watch(movementRangeProvider);
    return ShellPage(
      title: 'Movimientos',
      subtitle: 'Busca, filtra y ordena todo lo que has registrado.',
      action: PageAction(
        key: const Key('movements.add'),
        label: 'Registrar',
        icon: Icons.add,
        onPressed: () => unawaited(showAddTransactionSheet(context)),
      ),
      children: [
        const _FilterBar(),
        const SizedBox(height: 16),
        _Totals(movements: movements.value ?? const [], range: range),
        const SizedBox(height: 16),
        movements.when(
          loading: () => const GlassCard(
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, _) => const GlassCard(
            child: Text('No se pudieron cargar los movimientos.'),
          ),
          data: (txs) => _MovementsTable(txs: txs),
        ),
      ],
    );
  }
}

class _FilterBar extends ConsumerStatefulWidget {
  const _FilterBar();

  @override
  ConsumerState<_FilterBar> createState() => _FilterBarState();
}

class _FilterBarState extends ConsumerState<_FilterBar> {
  late final _search = TextEditingController(
    text: ref.read(movementFilterProvider).query,
  );
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onQuery(String q) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 200),
      () => ref
          .read(movementFilterProvider.notifier)
          .update((f) => f.copyWith(query: q)),
    );
  }

  Future<void> _pickRange(RangePreset p) async {
    final notifier = ref.read(movementRangeProvider.notifier);
    if (p != RangePreset.custom) return notifier.preset(p);
    final current = ref.read(movementRangeProvider);
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: current.preset == RangePreset.all
          ? null
          : DateTimeRange(
              start: current.from,
              end: current.to.subtract(const Duration(days: 1)),
            ),
      helpText: 'Elige el rango de fechas',
      saveText: 'Aplicar',
      cancelText: 'Cancelar',
    );
    if (picked != null) notifier.custom(picked);
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(movementFilterProvider);
    final range = ref.watch(movementRangeProvider);
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final notifier = ref.read(movementFilterProvider.notifier);
    final accountName = {
      for (final a in accounts) a.id: a.name,
    }[filter.accountId];
    final isDefault = filter.isDefault && range.preset == RangePreset.thisMonth;

    final search = TextField(
      key: const Key('movements.search'),
      controller: _search,
      onChanged: _onQuery,
      decoration: InputDecoration(
        hintText: 'Buscar por nombre, nota, cuenta o monto',
        prefixIcon: const Icon(Icons.search, size: 20),
        isDense: true,
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Borrar búsqueda',
                icon: const Icon(Icons.close, size: 18),
                onPressed: () {
                  _search.clear();
                  _onQuery('');
                  setState(() {});
                },
              ),
      ),
    );

    final controls = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _Segmented<TransactionDirection?>(
          key: const Key('movements.direction'),
          selected: filter.direction,
          options: const [
            (null, 'Todos'),
            (TransactionDirection.income, 'Ingresos'),
            (TransactionDirection.expense, 'Gastos'),
            (TransactionDirection.transfer, 'Transferencias'),
          ],
          onSelected: (d) =>
              notifier.update((f) => f.copyWith(direction: () => d)),
        ),
        _MenuPill<RangePreset>(
          key: const Key('movements.range'),
          icon: Icons.date_range,
          label: range.label,
          selected: range.preset,
          options: [for (final p in RangePreset.values) (p, p.label)],
          onSelected: (p) => unawaited(_pickRange(p)),
        ),
        _MenuPill<String?>(
          key: const Key('movements.account'),
          icon: Icons.account_balance_outlined,
          label: accountName ?? 'Todas las cuentas',
          selected: filter.accountId,
          options: [
            (null, 'Todas las cuentas'),
            for (final a in accounts) (a.id, a.name),
          ],
          onSelected: (id) =>
              notifier.update((f) => f.copyWith(accountId: () => id)),
        ),
        _MenuPill<MovementSort>(
          key: const Key('movements.sort'),
          icon: Icons.swap_vert,
          label: filter.sort.label,
          selected: filter.sort,
          options: [for (final s in MovementSort.values) (s, s.label)],
          onSelected: (s) => notifier.update((f) => f.copyWith(sort: s)),
        ),
        if (!isDefault)
          TextButton.icon(
            key: const Key('movements.reset'),
            onPressed: () {
              _search.clear();
              notifier.reset();
              ref
                  .read(movementRangeProvider.notifier)
                  .preset(RangePreset.thisMonth);
            },
            icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
            label: const Text('Limpiar'),
          ),
      ],
    );

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (_, c) => c.maxWidth >= 1100
            ? Row(
                children: [
                  SizedBox(width: 360, child: search),
                  const SizedBox(width: 12),
                  Expanded(child: controls),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [search, const SizedBox(height: 12), controls],
              ),
      ),
    );
  }
}

/// Count, incomes, expenses and balance of what the filter shows.
class _Totals extends ConsumerWidget {
  const _Totals({required this.movements, required this.range});

  final List<Transaction> movements;
  final MovementRange range;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final main =
        ref.watch(profileProvider).value?.defaultCurrency ?? Currency.hnl;
    final totals = summarize(movements)[main] ?? CurrencyTotals.zero(main);
    final net = totals.income - totals.expense;
    int countOf(TransactionDirection d) =>
        movements.where((t) => t.direction == d).length;
    final incomes = countOf(TransactionDirection.income);
    final expenses = countOf(TransactionDirection.expense);
    final tiles = [
      StatTile(
        icon: Icons.receipt_long_outlined,
        color: OrdoColors.indigoLight,
        label: 'Movimientos',
        value: '${movements.length}',
        caption: range.label,
      ),
      StatTile(
        icon: Icons.south_west,
        color: OrdoColors.income,
        label: 'Ingresos',
        value: totals.income.format(locale: _moneyLocale),
        valueColor: OrdoColors.income,
        caption: '$incomes ${incomes == 1 ? 'ingreso' : 'ingresos'}',
      ),
      StatTile(
        icon: Icons.north_east,
        color: OrdoColors.expense,
        label: 'Gastos',
        value: totals.expense.format(locale: _moneyLocale),
        valueColor: OrdoColors.expense,
        caption: '$expenses ${expenses == 1 ? 'gasto' : 'gastos'}',
      ),
      StatTile(
        icon: Icons.balance,
        color: OrdoColors.mint,
        label: 'Balance',
        value: net.minorUnits < 0
            ? '-${(-net).format(locale: _moneyLocale)}'
            : net.format(locale: _moneyLocale),
        valueColor: net.minorUnits < 0 ? OrdoColors.expense : null,
        caption: 'ingresos menos gastos',
      ),
    ];
    return LayoutBuilder(
      builder: (_, c) {
        final perRow = c.maxWidth >= 1000
            ? 4
            : c.maxWidth >= 520
            ? 2
            : 1;
        const gap = 16.0;
        final width = (c.maxWidth - gap * (perRow - 1)) / perRow;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final t in tiles) SizedBox(width: width, child: t),
          ],
        );
      },
    );
  }
}

/// The movements as a table on wide screens and a list on narrow ones,
/// a page at a time.
class _MovementsTable extends ConsumerStatefulWidget {
  const _MovementsTable({required this.txs});

  final List<Transaction> txs;

  static const pageSize = 100;

  @override
  ConsumerState<_MovementsTable> createState() => _MovementsTableState();
}

class _MovementsTableState extends ConsumerState<_MovementsTable> {
  int _shown = _MovementsTable.pageSize;

  @override
  Widget build(BuildContext context) {
    final txs = widget.txs;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final names = {for (final a in accounts) a.id: a.name};
    if (txs.isEmpty) {
      return GlassCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Center(
            child: Text(
              'No hay movimientos con estos filtros.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: OrdoColors.textMuted),
            ),
          ),
        ),
      );
    }
    final visible = txs.take(_shown).toList();
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: LayoutBuilder(
        builder: (_, c) {
          final wide = c.maxWidth >= 760;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide) const _HeaderRow(),
              for (final t in visible)
                wide
                    ? _TableRow(
                        key: ValueKey(t.id),
                        tx: t,
                        account: transactionAccounts(t, names),
                      )
                    : Padding(
                        key: ValueKey(t.id),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: TransactionTile(
                          tx: t,
                          accountName: transactionAccounts(t, names),
                          dateFormat: 'd MMM y · HH:mm',
                        ),
                      ),
              if (txs.length > _shown)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Center(
                    child: TextButton(
                      key: const Key('movements.more'),
                      onPressed: () => setState(
                        () => _shown += _MovementsTable.pageSize,
                      ),
                      child: Text(
                        'Mostrar más (${txs.length - _shown} restantes)',
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

const _dateWidth = 150.0;
const _accountWidth = 190.0;
const _amountWidth = 140.0;
const _actionsWidth = 44.0;

/// Column titles; date and amount toggle the order.
class _HeaderRow extends ConsumerWidget {
  const _HeaderRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sort = ref.watch(movementFilterProvider).sort;
    final notifier = ref.read(movementFilterProvider.notifier);
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: OrdoColors.textMuted,
      letterSpacing: 1.2,
    );
    Widget sortable(
      String label,
      MovementSort desc,
      MovementSort asc, {
      bool end = false,
    }) {
      final active = sort == desc || sort == asc;
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => notifier.update(
          (f) => f.copyWith(sort: sort == desc ? asc : desc),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: end
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            children: [
              Text(
                label,
                style: active ? style?.copyWith(color: OrdoColors.text) : style,
              ),
              const SizedBox(width: 4),
              Icon(
                !active
                    ? Icons.unfold_more
                    : sort == desc
                    ? Icons.arrow_downward
                    : Icons.arrow_upward,
                size: 14,
                color: active ? OrdoColors.mint : OrdoColors.textFaint,
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      margin: const EdgeInsets.only(bottom: 4),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: OrdoColors.glassBorder)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: _dateWidth,
            child: Align(
              alignment: Alignment.centerLeft,
              child: sortable(
                'FECHA',
                MovementSort.newest,
                MovementSort.oldest,
              ),
            ),
          ),
          Expanded(child: Text('DESCRIPCIÓN', style: style)),
          SizedBox(
            width: _accountWidth,
            child: Text('CUENTA', style: style),
          ),
          SizedBox(
            width: _amountWidth,
            child: Align(
              alignment: Alignment.centerRight,
              child: sortable(
                'MONTO',
                MovementSort.largest,
                MovementSort.smallest,
                end: true,
              ),
            ),
          ),
          const SizedBox(width: _actionsWidth),
        ],
      ),
    );
  }
}

class _TableRow extends ConsumerStatefulWidget {
  const _TableRow({required this.tx, required this.account, super.key});

  final Transaction tx;
  final String? account;

  @override
  ConsumerState<_TableRow> createState() => _TableRowState();
}

class _TableRowState extends ConsumerState<_TableRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final tx = widget.tx;
    final small = Theme.of(context).textTheme.bodySmall;
    final note = loanLabel(tx) ?? tx.note?.trim();
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: InkWell(
        key: Key('movements.tx.${tx.id}'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => unawaited(showAddTransactionSheet(context, edit: tx)),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: _hover ? OrdoColors.glass : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              SizedBox(
                width: _dateWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      DateFormat('d MMM y', 'es').format(tx.occurredAt),
                      style: sora(13, FontWeight.w600),
                    ),
                    Text(
                      DateFormat('HH:mm', 'es').format(tx.occurredAt),
                      style: small,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    TransactionIcon(tx: tx),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            transactionTitle(tx),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          if (note != null && note.isNotEmpty)
                            Text(
                              note,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: small,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: _accountWidth,
                child: Text(
                  widget.account ?? 'Sin cuenta',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: small,
                ),
              ),
              SizedBox(
                width: _amountWidth,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TransactionAmount(tx: tx),
                ),
              ),
              SizedBox(
                width: _actionsWidth,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 160),
                  opacity: _hover ? 1 : 0,
                  child: IconButton(
                    tooltip: 'Eliminar',
                    iconSize: 18,
                    icon: const Icon(
                      Icons.delete_outline,
                      color: OrdoColors.expense,
                    ),
                    onPressed: () =>
                        deleteTransactionWithUndo(context, ref, tx),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pill-shaped options, one selected.
class _Segmented<T> extends StatelessWidget {
  const _Segmented({
    required this.options,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: OrdoColors.glass,
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: OrdoColors.glassBorder),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Flexible so a narrow screen shrinks the labels instead of
        // overflowing.
        for (final (value, label) in options)
          Flexible(
            child: GestureDetector(
              onTap: () => onSelected(value),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: value == selected
                        ? OrdoColors.indigo
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: sora(13, FontWeight.w600).copyWith(
                        color: value == selected
                            ? Colors.white
                            : OrdoColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// A pill that opens a menu of [options].
class _MenuPill<T> extends StatelessWidget {
  const _MenuPill({
    required this.icon,
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final IconData icon;
  final String label;
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
    tooltip: '',
    initialValue: selected,
    onSelected: onSelected,
    color: OrdoColors.sheet,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    itemBuilder: (_) => [
      for (final (value, text) in options)
        PopupMenuItem(value: value, child: Text(text)),
    ],
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: OrdoColors.glass,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: OrdoColors.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: OrdoColors.mint),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sora(13, FontWeight.w600),
            ),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.expand_more, size: 16, color: OrdoColors.textMuted),
        ],
      ),
    ),
  );
}
