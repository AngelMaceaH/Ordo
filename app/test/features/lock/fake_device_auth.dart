import 'dart:async';

import 'package:ordo/features/lock/domain/device_auth.dart';

/// Answers each prompt with the next of [answers]; without one, it stays
/// open until [answer].
final class FakeDeviceAuth implements DeviceAuth {
  FakeDeviceAuth([List<AuthOutcome> answers = const []])
    : answers = [...answers];

  final List<AuthOutcome> answers;
  int asked = 0;
  Completer<AuthOutcome>? _open;

  void answer(AuthOutcome outcome) => _open!.complete(outcome);

  @override
  Future<AuthOutcome> authenticate(String reason) {
    asked++;
    if (answers.isNotEmpty) return Future.value(answers.removeAt(0));
    return (_open = Completer()).future;
  }

  @override
  Future<void> cancel() async => _open?.complete(AuthOutcome.interrupted);
}
