/// Notifications shown by the operating system.
abstract interface class SystemAlerts {
  /// False when the system has Ordo's notifications turned off.
  Future<bool> show(Alert alert);

  /// With a [button] that says it was drunk.
  Future<bool> remindWater({
    required String title,
    required String body,
    required String button,
  });

  /// What the user clicked.
  Stream<AlertClick> get clicks;
}

/// With `movementId` it has buttons to confirm or discard that movement.
typedef Alert = ({String title, String body, String? movementId});

enum AlertAction { open, confirm, discard, openWater, drinkWater }

/// Only [AlertAction.confirm] and [AlertAction.discard] carry a movement.
typedef AlertClick = ({AlertAction action, String? movementId});
