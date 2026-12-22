import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';

/// The shown month with arrows to the other months that have data; tapping
/// the name lists them all.
class MonthSwitcher extends ConsumerWidget {
  const MonthSwitcher({super.key});

  static String label(DateTime m) => toBeginningOfSentenceCase(
    DateFormat(
      m.year == DateTime.now().year ? 'MMMM' : "MMMM 'de' y",
      'es',
    ).format(m),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Newest first.
    final months = ref.watch(activeMonthsProvider).value ?? const <DateTime>[];
    final shown = ref.watch(shownMonthProvider);
    final notifier = ref.read(selectedMonthProvider.notifier);
    final i = months.indexOf(shown);
    final older = i >= 0 && i + 1 < months.length ? months[i + 1] : null;
    final newer = i > 0 ? months[i - 1] : null;
    final title = Text(
      label(shown),
      key: const Key('month.title'),
      style: Theme.of(context).textTheme.titleMedium,
    );
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: months.length < 3
                ? title
                : PopupMenuButton<DateTime>(
                    key: const Key('month.menu'),
                    tooltip: 'Elegir mes',
                    position: PopupMenuPosition.under,
                    initialValue: shown,
                    onSelected: notifier.select,
                    itemBuilder: (_) => [
                      for (final m in months)
                        PopupMenuItem(value: m, child: Text(label(m))),
                    ],
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(child: title),
                        const SizedBox(width: 4),
                        const Icon(Icons.expand_more, size: 18),
                      ],
                    ),
                  ),
          ),
        ),
        if (months.length > 1) ...[
          IconButton(
            tooltip: 'Mes anterior',
            onPressed: older == null ? null : () => notifier.select(older),
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            tooltip: 'Mes siguiente',
            onPressed: newer == null ? null : () => notifier.select(newer),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ],
    );
  }
}
