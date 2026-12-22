import 'package:flutter/services.dart';
import 'package:ordo/features/alerts/domain/window_presence.dart';

/// Talks to `windows/runner/window_presence.cpp`.
final class ChannelWindowPresence implements WindowPresence {
  const ChannelWindowPresence();

  static const _channel = MethodChannel('ordo/window');

  @override
  Future<void> setKeepOpen({required bool enabled}) =>
      _channel.invokeMethod('setKeepOpen', enabled);

  @override
  Future<bool> startsWithWindows() async =>
      await _channel.invokeMethod<bool>('startsWithWindows') ?? false;

  @override
  Future<bool> setStartWithWindows({required bool enabled}) async =>
      await _channel.invokeMethod<bool>('setStartWithWindows', enabled) ??
      false;
}
