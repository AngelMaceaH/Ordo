import 'package:flutter/services.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/planning/domain/payment_reminder.dart';

/// Talks to `ReminderChannelHandler.kt`.
final class ChannelPaymentReminder implements PaymentReminder {
  const ChannelPaymentReminder();

  static const _channel = MethodChannel('ordo/reminder');

  @override
  Future<bool> isOn() async =>
      await _channel.invokeMethod<bool>('payments') ?? false;

  @override
  Future<bool> turnOn() async =>
      await _channel.invokeMethod<bool>('turnOnPayments') ?? false;

  @override
  Future<void> turnOff() => _channel.invokeMethod<void>('turnOffPayments');

  @override
  Future<void> tell(List<PaymentNotice> notices) =>
      _channel.invokeMethod<void>('tellPayments', {
        for (final n in notices) dayKey(n.day): [n.title, n.text],
      });
}
