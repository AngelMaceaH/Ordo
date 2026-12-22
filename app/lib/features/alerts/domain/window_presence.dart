/// How the desktop app stays around when its window is closed.
abstract interface class WindowPresence {
  /// Closing the window leaves Ordo running next to the clock.
  Future<void> setKeepOpen({required bool enabled});

  Future<bool> startsWithWindows();

  /// False when Windows did not accept the change.
  Future<bool> setStartWithWindows({required bool enabled});
}
