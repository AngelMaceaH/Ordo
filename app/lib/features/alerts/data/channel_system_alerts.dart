import 'dart:async';

import 'package:flutter/services.dart';
import 'package:ordo/features/alerts/domain/system_alerts.dart';

/// Talks to `windows/runner/toast_alerts.cpp`.
final class ChannelSystemAlerts implements SystemAlerts {
  ChannelSystemAlerts() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'activated') {
        _clicks.add(parseClick(call.arguments as String));
      }
    });
  }

  static const _channel = MethodChannel('ordo/alerts');

  final _clicks = StreamController<AlertClick>.broadcast();

  /// `confirm:<id>`, `discard:<id>` or empty for the notification itself.
  static AlertClick parseClick(String arguments) {
    final [name, ...rest] = arguments.split(':');
    final action = AlertAction.values.asNameMap()[name];
    if (action == null || rest.isEmpty) {
      return (action: AlertAction.open, movementId: null);
    }
    return (action: action, movementId: rest.join(':'));
  }

  @override
  Stream<AlertClick> get clicks => _clicks.stream;

  @override
  Future<bool> show(Alert alert) async =>
      await _channel.invokeMethod<bool>('show', {
        'title': alert.title,
        'body': alert.body,
        'id': ?alert.movementId,
      }) ??
      false;

  void dispose() {
    _channel.setMethodCallHandler(null);
    unawaited(_clicks.close());
  }
}
