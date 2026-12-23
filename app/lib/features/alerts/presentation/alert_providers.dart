import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/alerts/data/channel_system_alerts.dart';
import 'package:ordo/features/alerts/domain/pending_alerts.dart';
import 'package:ordo/features/alerts/domain/system_alerts.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Only Windows for now; null elsewhere.
final systemAlertsProvider = Provider<SystemAlerts?>((ref) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) return null;
  final alerts = ChannelSystemAlerts();
  ref.onDispose(alerts.dispose);
  return alerts;
});

const _prefKey = 'ordo.alerts';

/// Whether Ordo notifies on this device. On until the user turns it off.
final alertsEnabledProvider = NotifierProvider<AlertsEnabled, bool>(
  AlertsEnabled.new,
);

class AlertsEnabled extends Notifier<bool> {
  @override
  bool build() {
    unawaited(_load());
    return true;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = prefs.getBool(_prefKey) ?? true;
    } on Exception {
      // No storage (tests): stays on.
    }
  }

  Future<void> set({required bool enabled}) async {
    state = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, enabled);
    } on Exception {
      // Keeps working for this session.
    }
  }
}

/// What each user has been told. Apart from [pendingAlertsProvider], which
/// restarts when the session is checked again, often in the middle of a sync.
final _newsProvider = Provider<NewPending>((ref) {
  ref.watch(authUserProvider.select((user) => user.value?.id));
  return NewPending();
});

/// While the app is open, even minimized, notifies about each movement to
/// review that a sync brings. Kept alive by the root widget.
final pendingAlertsProvider = Provider<void>((ref) {
  final alerts = ref.watch(systemAlertsProvider);
  final ready = ref.watch(sessionStatusProvider) == SessionStatus.ready;
  if (alerts == null || !ready) return;
  final news = ref.watch(_newsProvider);
  // Loads the saved choices before the first notice.
  ref
    ..read(alertsEnabledProvider)
    ..read(hideAmountsProvider)
    ..listen(pendingReviewProvider, (_, next) {
      final pending = next.value;
      if (pending == null || next.isLoading) return;
      final fresh = news.take(pending);
      if (fresh.isEmpty || !ref.read(alertsEnabledProvider)) return;
      unawaited(
        _show(
          alerts,
          pendingAlert(fresh, hideAmounts: ref.read(hideAmountsProvider)),
        ),
      );
    }, fireImmediately: true);
});

/// Does what a notification's button says. The movement may have been
/// resolved elsewhere since it was shown.
final alertResolverProvider = Provider<Future<void> Function(AlertClick)>(
  (ref) => (click) async {
    final pending = ref.read(pendingReviewProvider).value ?? const [];
    if (!pending.any((tx) => tx.id == click.movementId)) return;
    final repo = ref.read(transactionRepositoryProvider);
    final id = click.movementId!;
    await switch (click.action) {
      AlertAction.confirm => repo.confirm(id),
      AlertAction.discard => repo.delete(id),
      AlertAction.open ||
      AlertAction.openWater ||
      AlertAction.drinkWater => Future<void>.value(),
    };
  },
);

Future<void> _show(SystemAlerts alerts, Alert alert) async {
  try {
    await alerts.show(alert);
  } on PlatformException {
    // The movement still waits in "Por revisar".
  }
}
