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

  /// `confirm:<id>`, `discard:<id>` or empty for the notification itself;
  /// `water` and `water:drink` for the one of the water.
  static AlertClick parseClick(String arguments) {
    if (arguments == 'water') {
      return (action: AlertAction.openWater, movementId: null);
    }
    if (arguments == 'water:drink') {
      return (action: AlertAction.drinkWater, movementId: null);
    }
    final [name, ...rest] = arguments.split(':');
    final action = AlertAction.values.asNameMap()[name];
    if (action != AlertAction.confirm && action != AlertAction.discard ||
        rest.isEmpty) {
      return (action: AlertAction.open, movementId: null);
    }
    return (action: action!, movementId: rest.join(':'));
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

  @override
  Future<bool> remindWater({
    required String title,
    required String body,
    required String button,
  }) async =>
      await _channel.invokeMethod<bool>('show', {
        'title': title,
        'body': body,
        'water': button,
      }) ??
      false;

  void dispose() {
    _channel.setMethodCallHandler(null);
    unawaited(_clicks.close());
  }
}
