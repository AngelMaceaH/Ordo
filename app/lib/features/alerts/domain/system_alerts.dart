/// Notifications shown by the operating system.
abstract interface class SystemAlerts {
  /// False when the system has Ordo's notifications turned off.
  Future<bool> show(Alert alert);

  /// What the user clicked.
  Stream<AlertClick> get clicks;
}

/// With `movementId` it has buttons to confirm or discard that movement.
typedef Alert = ({String title, String body, String? movementId});

enum AlertAction { open, confirm, discard }

/// [AlertAction.open] carries no movement.
typedef AlertClick = ({AlertAction action, String? movementId});
