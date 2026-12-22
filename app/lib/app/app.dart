import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/aurora_background.dart';
import 'package:ordo/app/ui/topo_background.dart';
import 'package:ordo/features/alerts/domain/system_alerts.dart';
import 'package:ordo/features/alerts/presentation/alert_providers.dart';
import 'package:ordo/features/alerts/presentation/window_providers.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/capture/presentation/notification_providers.dart';

class OrdoApp extends ConsumerStatefulWidget {
  const OrdoApp({super.key});

  @override
  ConsumerState<OrdoApp> createState() => _OrdoAppState();
}

class _OrdoAppState extends ConsumerState<OrdoApp> {
  Brightness? _shown;
  StreamSubscription<AlertClick>? _alertClicks;
  Timer? _alertCheck;

  @override
  void initState() {
    super.initState();
    final alerts = ref.read(systemAlertsProvider);
    if (alerts != null) {
      _alertClicks = alerts.clicks.listen((click) {
        if (click.action == AlertAction.open) {
          // "Por revisar" is on the home page.
          ref.read(routerProvider).go(AppRoutes.home);
        } else {
          unawaited(ref.read(alertResolverProvider)(click));
        }
      });
      // Providers refresh with the frames, and a hidden window draws none:
      // without this, alerts would stop when the session is renewed.
      _alertCheck = Timer.periodic(
        const Duration(minutes: 1),
        (_) => ref.read(pendingAlertsProvider),
      );
    }
    if (ref.read(windowPresenceProvider) != null) ref.read(keepOpenProvider);
  }

  @override
  void dispose() {
    unawaited(_alertClicks?.cancel());
    _alertCheck?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..watch(pendingAlertsProvider)
      ..listen(authUserProvider, (before, now) {
        final signedOut =
            before?.value != null && now.hasValue && now.value == null;
        // The phone stops sending on its own for who left.
        if (signedOut) {
          unawaited(ref.read(deviceNotificationsProvider)?.clearUpload());
        }
      });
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
