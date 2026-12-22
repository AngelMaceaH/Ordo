import 'dart:async';

import 'package:flutter/services.dart';
import 'package:ordo/features/alerts/domain/system_alerts.dart';

/// Talks to `windows/runner/toast_alerts.cpp`.
final class ChannelSystemAlerts implements SystemAlerts {
  ChannelSystemAlerts() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'opened') _opened.add(null);
    });
  }

  static const _channel = MethodChannel('ordo/alerts');

  final _opened = StreamController<void>.broadcast();

  @override
  Stream<void> get opened => _opened.stream;

  @override
  Future<bool> show(Alert alert) async =>
      await _channel.invokeMethod<bool>('show', {
        'title': alert.title,
        'body': alert.body,
      }) ??
      false;

  void dispose() {
    _channel.setMethodCallHandler(null);
    unawaited(_opened.close());
  }
}
