import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/aurora_background.dart';
import 'package:ordo/app/ui/topo_background.dart';

class OrdoApp extends ConsumerStatefulWidget {
  const OrdoApp({super.key});

  @override
  ConsumerState<OrdoApp> createState() => _OrdoAppState();
}

class _OrdoAppState extends ConsumerState<OrdoApp> {
  Brightness? _shown;

  @override
  Widget build(BuildContext context) {
    final brightness = ref.watch(brightnessProvider);
    final light = brightness == Brightness.light;
    final theme = light ? OrdoTheme.light() : OrdoTheme.dark();
    if (_shown != null && _shown != brightness) {
      // Widgets read the palette in build; rebuild all of them once.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _rebuildAll(context as Element);
      });
    }
    _shown = brightness;
    return MaterialApp.router(
      title: 'Ordo',
      debugShowCheckedModeBanner: false,
      theme: theme,
      routerConfig: ref.watch(routerProvider),
      builder: (_, child) {
        final page = child ?? const SizedBox.shrink();
        return light
            ? TopoBackground(child: page)
            : AuroraBackground(child: page);
      },
    );
  }

  static void _rebuildAll(Element root) {
    void mark(Element e) {
      e
        ..markNeedsBuild()
        ..visitChildren(mark);
    }

    root.visitChildren(mark);
  }
}
