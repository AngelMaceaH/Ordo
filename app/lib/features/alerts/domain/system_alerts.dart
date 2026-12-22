/// Notifications shown by the operating system.
abstract interface class SystemAlerts {
  /// False when the system has Ordo's notifications turned off.
  Future<bool> show(Alert alert);

  /// Fires when the user clicks one.
  Stream<void> get opened;
}

typedef Alert = ({String title, String body});
