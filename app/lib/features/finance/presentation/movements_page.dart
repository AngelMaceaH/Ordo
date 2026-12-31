import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/shell.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/app/ui/sheet.dart';
import 'package:ordo/app/ui/stat_tile.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/money_month.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/finance/domain/movement_filter.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// Views of the section on phones; bigger screens have Reportes in the side
/// bar.
const List<(String, String)> movementTabs = [
  (AppRoutes.movements, 'Lista'),
  (AppRoutes.reports, 'Reportes'),
];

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

  factory MovementRange.of(
    RangePreset preset,
    DateTime now,
    MoneyMonths months,
  ) {
    final month = months.current;
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    return switch (preset) {
      RangePreset.thisMonth || RangePreset.custom => MovementRange(
        RangePreset.thisMonth,
        month.from,
        month.to,
      ),
      RangePreset.lastMonth => MovementRange(
        preset,
        months.previous(month).from,
        month.from,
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
  MovementRange build() => MovementRange.of(
    RangePreset.thisMonth,
    DateTime.now(),
    ref.watch(moneyMonthsProvider),
  );

  void preset(RangePreset p) => state = MovementRange.of(
    p,
    DateTime.now(),
    ref.read(moneyMonthsProvider),
  );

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
  final categories = ref.watch(categoriesProvider).value ?? const <Category>[];
  final wholes = {
    for (final e in categories.wholes.entries) e.key: e.value.id,
  };
  return ref
      .watch(_rangeMovementsProvider)
      .whenData(
        (txs) => applyMovementFilter(
          txs,
          filter,
          accountNames: names,
          wholes: wholes,
        ),
      );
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
      amounts: true,
      tabs: MediaQuery.sizeOf(context).width < wideLayout ? movementTabs : null,
      current: AppRoutes.movements,
      action: PageAction(
        key: const Key('movements.add'),
        label: 'Registrar',
        icon: Icons.add,
        onPhone: false,
        onPressed: () => unawaited(showAddTransactionSheet(context)),
      ),
      children: [
        const _FilterBar(),
        const SizedBox(height: 16),
        ...movements.when(
          loading: () => [const SkeletonList(rows: 8)],
          error: (_, _) => [
            StateView.error(
              title: 'No se pudieron cargar los movimientos',
              onRetry: () => ref.invalidate(_rangeMovementsProvider),
            ),
          ],
          data: (txs) => [
            if (txs.isNotEmpty) ...[
              _Totals(movements: txs, range: range),
              const SizedBox(height: 16),
            ],
            _MovementsTable(txs: txs),
          ],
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

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(movementFilterProvider);
    final range = ref.watch(movementRangeProvider);
    final notifier = ref.read(movementFilterProvider.notifier);
    final menusInUse =
        filter.accountId != null ||
        filter.categoryId != null ||
        filter.sort != const MovementFilter().sort ||
        range.preset != RangePreset.thisMonth;
    final isDefault = filter.isDefault && range.preset == RangePreset.thisMonth;

    final search = TextField(
      key: const Key('movements.search'),
      controller: _search,
      onChanged: _onQuery,
      decoration: InputDecoration(
        hintText: 'Buscar',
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

    final direction = SegmentedTabs<TransactionDirection?>(
      key: const Key('movements.direction'),
      selected: filter.direction,
      options: const [
        (null, 'Todos'),
        (TransactionDirection.income, 'Ingresos'),
        (TransactionDirection.expense, 'Gastos'),
        (TransactionDirection.transfer, 'Transferencias'),
      ],
      onSelected: (d) => notifier.update((f) => f.copyWith(direction: () => d)),
    );
    final clear = isDefault
        ? null
        : TextButton(
            key: const Key('movements.reset'),
            onPressed: () {
              _search.clear();
              notifier.reset();
              ref
                  .read(movementRangeProvider.notifier)
                  .preset(RangePreset.thisMonth);
            },
            child: const Text('Limpiar'),
          );

    if (MediaQuery.sizeOf(context).width < fullSideBar) {
      // Phones and tablets: the rest of the filters wait behind one button.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: search),
              const SizedBox(width: 8),
              Badge(
                isLabelVisible: menusInUse,
                smallSize: 9,
                backgroundColor: OrdoColors.accent,
                child: IconButton(
                  key: const Key('movements.filters'),
                  tooltip: 'Más filtros',
                  style: IconButton.styleFrom(
                    backgroundColor: OrdoColors.glass,
                    fixedSize: const Size.square(48),
                  ),
                  icon: const Icon(Icons.tune, size: 20),
                  onPressed: () => unawaited(
                    showOrdoSheet<void>(
                      context,
                      builder: (_) => const _FilterSheet(),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          direction,
          if (clear != null)
            Align(alignment: Alignment.centerRight, child: clear),
        ],
      );
    }
    final menus = Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const _RangeMenu(),
        const _AccountMenu(),
        const _CategoryMenu(),
        const _SortMenu(),
        ?clear,
      ],
    );
    return LayoutBuilder(
      builder: (_, c) => c.maxWidth >= 1500
          ? Row(
              children: [
                SizedBox(width: 360, child: search),
                const SizedBox(width: 12),
                direction,
                const SizedBox(width: 12),
                Expanded(child: menus),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: search),
                    const SizedBox(width: 12),
                    direction,
                  ],
                ),
                const SizedBox(height: 12),
                menus,
              ],
            ),
    );
  }
}

/// The filters that phones keep behind a button.
class _FilterSheet extends StatelessWidget {
  const _FilterSheet();

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return SheetBody(
      action: FilledButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Listo'),
      ),
      children: [
        for (final (label, menu) in const [
          ('Fechas', _RangeMenu()),
          ('Cuenta', _AccountMenu()),
          ('Categoría', _CategoryMenu()),
          ('Orden', _SortMenu()),
        ]) ...[
          Text(label, style: small),
          const SizedBox(height: 6),
          Align(alignment: Alignment.centerLeft, child: menu),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}

class _RangeMenu extends ConsumerWidget {
  const _RangeMenu();

  Future<void> _pickRange(
    BuildContext context,
    WidgetRef ref,
    RangePreset p,
  ) async {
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
      // It fills the window otherwise, however big.
      builder: (context, child) => MediaQuery.sizeOf(context).width < wideLayout
          ? child!
          : Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(OrdoRadius.lg),
                child: SizedBox(width: 460, height: 640, child: child),
              ),
            ),
      saveText: 'Aplicar',
      cancelText: 'Cancelar',
    );
    if (picked != null) notifier.custom(picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = ref.watch(movementRangeProvider);
    return _MenuPill<RangePreset>(
      key: const Key('movements.range'),
      icon: Icons.date_range,
      label: range.preset == RangePreset.custom
          ? range.label
          : range.preset.label,
      selected: range.preset,
      options: [for (final p in RangePreset.values) (p, p.label)],
      onSelected: (p) => unawaited(_pickRange(context, ref, p)),
    );
  }
}

class _AccountMenu extends ConsumerWidget {
  const _AccountMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final id = ref.watch(movementFilterProvider).accountId;
    return _MenuPill<String?>(
      key: const Key('movements.account'),
      icon: Icons.account_balance_outlined,
      label:
          accounts.where((a) => a.id == id).firstOrNull?.name ??
          'Todas las cuentas',
      selected: id,
      options: [
        (null, 'Todas las cuentas'),
        for (final a in accounts) (a.id, a.name),
      ],
      onSelected: (id) => ref
          .read(movementFilterProvider.notifier)
          .update((f) => f.copyWith(accountId: () => id)),
    );
  }
}

class _CategoryMenu extends ConsumerWidget {
  const _CategoryMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final id = ref.watch(movementFilterProvider).categoryId;
    return _MenuPill<String?>(
      key: const Key('movements.category'),
      icon: Icons.sell_outlined,
      label: id == MovementFilter.noCategory
          ? 'Sin categoría'
          : categories.where((c) => c.id == id).firstOrNull?.name ??
                'Todas las categorías',
      selected: id,
      options: [
        (null, 'Todas las categorías'),
        for (final c in categories.nested)
          (c.id, c.parentId == null ? c.name : '    ${c.name}'),
        (MovementFilter.noCategory, 'Sin categoría'),
      ],
      onSelected: (id) => ref
          .read(movementFilterProvider.notifier)
          .update((f) => f.copyWith(categoryId: () => id)),
    );
  }
}

class _SortMenu extends ConsumerWidget {
  const _SortMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sort = ref.watch(movementFilterProvider).sort;
    return _MenuPill<MovementSort>(
      key: const Key('movements.sort'),
      icon: Icons.swap_vert,
      label: sort.label,
      selected: sort,
      options: [for (final s in MovementSort.values) (s, s.label)],
      onSelected: (s) => ref
          .read(movementFilterProvider.notifier)
          .update((f) => f.copyWith(sort: s)),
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
    final direction = ref.watch(movementFilterProvider).direction;
    bool shows(TransactionDirection d) => direction == null || direction == d;
    var moved = Money(0, main);
    for (final t in movements) {
      if (t.isTransfer && t.amount.currency == main) moved += t.amount;
    }
    // Only the figures the filter can have.
    final tiles = [
      StatTile(
        label: 'Movimientos',
        value: '${movements.length}',
        caption: range.label,
      ),
      if (shows(TransactionDirection.income))
        StatTile(
          label: 'Ingresos',
          value: moneyText(context, totals.income),
          valueColor: OrdoColors.income,
          caption: '$incomes ${incomes == 1 ? 'ingreso' : 'ingresos'}',
        ),
      if (shows(TransactionDirection.expense))
        StatTile(
          label: 'Gastos',
          value: moneyText(context, totals.expense),
          caption: '$expenses ${expenses == 1 ? 'gasto' : 'gastos'}',
        ),
      if (direction == TransactionDirection.transfer)
        StatTile(
          label: 'Transferido',
          value: moneyText(context, moved),
          caption: 'entre tus cuentas',
        ),
      if (direction == null)
        StatTile(
          label: 'Balance',
          value: net.minorUnits < 0
              ? '-${moneyText(context, -net)}'
              : moneyText(context, net),
          valueColor: net.minorUnits < 0 ? OrdoColors.expense : null,
          caption: 'ingresos menos gastos',
        ),
    ];
    return KpiGrid(tiles: tiles);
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
      return const StateView.empty(
        icon: Icons.search_off,
        title: 'No hay movimientos con estos filtros',
        detail: 'Prueba con otras fechas, cuenta o categoría.',
      );
    }
    final visible = txs.take(_shown).toList();
    return LayoutBuilder(
      builder: (_, c) {
        final wide = c.maxWidth >= 760;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide) const _HeaderRow(),
            for (final (i, t) in visible.indexed) ...[
              if (i > 0) const Divider(),
              if (wide)
                _TableRow(
                  key: ValueKey(t.id),
                  tx: t,
                  account: transactionAccounts(t, names),
                )
              else
                TransactionTile(
                  key: ValueKey(t.id),
                  tx: t,
                  accountName: transactionAccounts(t, names),
                  dateFormat: 'd MMM y',
                ),
            ],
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
            if (ref.watch(movementFilterProvider).direction ==
                TransactionDirection.expense)
              _TotalRow(expenses: txs, wide: wide),
          ],
        );
      },
    );
  }
}

/// Closes the list of expenses with what they add up to, also those not
/// loaded yet. Same figure as in [_Totals]; what it leaves out is told.
class _TotalRow extends ConsumerWidget {
  const _TotalRow({required this.expenses, required this.wide});

  final List<Transaction> expenses;
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final main =
        ref.watch(profileProvider).value?.defaultCurrency ?? Currency.hnl;
    final totals = summarize(expenses);
    final total = (totals[main] ?? CurrencyTotals.zero(main)).expense;
    final inInstallments = expenses.where((t) => t.installments != null).length;
    final leftOut = [
      for (final e in totals.entries)
        if (e.key != main) moneyText(context, e.value.expense),
      if (inInstallments > 0)
        inInstallments == 1
            ? '1 compra a cuotas'
            : '$inInstallments compras a cuotas',
    ];
    final theme = Theme.of(context).textTheme;
    final amount = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Text(
        moneyText(context, total),
        style: sora(16, FontWeight.w600).copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    return MergeSemantics(
      child: Container(
        key: const Key('movements.total'),
        margin: const EdgeInsets.only(top: 4),
        padding: EdgeInsets.symmetric(horizontal: wide ? 12 : 0, vertical: 16),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: OrdoColors.textMuted)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Total gastado', style: theme.titleSmall),
                  if (leftOut.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Sin incluir ${leftOut.join(' ni ')}',
                      style: theme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (wide) ...[
              SizedBox(width: _amountWidth, child: amount),
              const SizedBox(width: _actionsWidth),
            ] else
              RowEnd(child: amount),
          ],
        ),
      ),
    );
  }
}

const _dateWidth = 150.0;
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
                color: active ? OrdoColors.accent : OrdoColors.textFaint,
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: OrdoColors.glassBorder)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: _dateWidth,
            child: Align(
              alignment: Alignment.centerLeft,
              child: sortable(
                'Fecha',
                MovementSort.newest,
                MovementSort.oldest,
              ),
            ),
          ),
          Expanded(flex: 4, child: Text('Descripción', style: style)),
          const SizedBox(width: 12),
          Expanded(flex: 3, child: Text('Cuenta', style: style)),
          SizedBox(
            width: _amountWidth,
            child: Align(
              alignment: Alignment.centerRight,
              child: sortable(
                'Monto',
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
            // Not Colors.transparent: fading from it passes through gray.
            color: OrdoColors.glass.withValues(alpha: _hover ? 0.5 : 0),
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
                flex: 4,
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
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: Text(
                  widget.account ?? 'Sin cuenta',
                  maxLines: 2,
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
                  opacity: _hover ? 1 : 0.55,
                  child: IconButton(
                    tooltip: 'Eliminar',
                    iconSize: 18,
                    icon: Icon(
                      Icons.delete_outline,
                      color: _hover ? OrdoColors.expense : OrdoColors.textMuted,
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
  Widget build(BuildContext context) => PopupMenuButton<int>(
    tooltip: '',
    // By position: the menu takes a null value for closing it.
    initialValue: options.indexWhere((o) => o.$1 == selected),
    onSelected: (i) => onSelected(options[i].$1),
    color: OrdoColors.sheet,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    itemBuilder: (_) => [
      for (final (i, (_, text)) in options.indexed)
        PopupMenuItem(value: i, child: Text(text)),
    ],
    child: Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: OrdoColors.glass,
        borderRadius: BorderRadius.circular(OrdoRadius.md),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: OrdoColors.textMuted),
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
          Icon(Icons.expand_more, size: 16, color: OrdoColors.textMuted),
        ],
      ),
    ),
  );
}
