import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/features/home_widgets/domain/home_widgets.dart';
import 'package:ordo/features/home_widgets/presentation/home_widget_providers.dart';

/// Puts the widgets on the home screen and says how the amount shows there.
class HomeWidgetSettings extends ConsumerWidget {
  const HomeWidgetSettings({super.key});

  static const Map<HomeWidgetKind, (String, String)> _kinds = {
    HomeWidgetKind.spend: ('Puedes gastar', 'Con un botón para anotar gastos'),
    HomeWidgetKind.water: ('Agua', 'Marca un vaso sin abrir Ordo'),
    HomeWidgetKind.streak: ('Racha', 'Tus días seguidos y tu nivel'),
    HomeWidgetKind.sleep: ('Sueño', 'Cuánto dormiste y cuándo acostarte'),
    HomeWidgetKind.weight: ('Peso', 'El último, y un botón para anotar'),
  };

  Future<void> _add(
    BuildContext context,
    WidgetRef ref,
    HomeWidgetKind kind,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    var asked = false;
    try {
      asked = await ref.read(homeWidgetsProvider)?.add(kind) ?? false;
    } on PlatformException {
      // The same way out as a phone that can't.
    }
    if (asked) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Mantén presionada la pantalla de inicio de tu teléfono, toca '
          'Widgets y busca Ordo.',
        ),
      ),
    );
  }

  Future<void> _setAlways(
    BuildContext context,
    WidgetRef ref, {
    required bool on,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(homeWidgetsProvider)?.setAlwaysShows(on: on);
    } on PlatformException {
      messenger.showSnackBar(
        const SnackBar(content: Text('No se pudo cambiar. Intenta de nuevo.')),
      );
    }
    ref.invalidate(widgetAlwaysShowsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final small = Theme.of(context).textTheme.bodySmall;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RowGroup(
            children: [
              for (final MapEntry(key: kind, value: (title, about))
                  in _kinds.entries)
                ListRow(
                  key: Key('widgets.add.${kind.name}'),
                  title: title,
                  subtitle: about,
                  trailing: const Icon(Icons.add, semanticLabel: 'Agregar'),
                  onTap: () => _add(context, ref, kind),
                ),
            ],
          ),
          const SizedBox(height: 12),
          MergeSemantics(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Mostrar siempre lo que puedes gastar'),
                      Text(
                        'Lo verá quien mire tu pantalla.',
                        style: small,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Switch(
                  key: const Key('widgets.always'),
                  value: ref.watch(widgetAlwaysShowsProvider).value ?? false,
                  onChanged: (on) => _setAlways(context, ref, on: on),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
