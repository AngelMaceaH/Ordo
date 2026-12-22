import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/lock/domain/device_auth.dart';
import 'package:ordo/features/lock/presentation/lock_providers.dart';
import 'package:ordo/features/lock/presentation/lock_screen.dart';

/// Hides the whole app, with its windows, until the phone's owner unlocks
/// it. Goes around the navigator. Without a lock (Windows) it does nothing.
class LockGate extends ConsumerStatefulWidget {
  const LockGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<LockGate> createState() => _LockGateState();
}

class _LockGateState extends ConsumerState<LockGate>
    with WidgetsBindingObserver {
  late bool _inFront;

  /// Ask without a tap, once per visit: asking again after a cancelled
  /// prompt would never end.
  bool _askAlone = true;
  bool _leftWhileAsking = false;

  AppLock get _lock => ref.read(appLockProvider.notifier);

  /// With nobody signed in there is nothing to protect.
  bool get _protects {
    final user = ref.read(authUserProvider);
    final signedOut = user.hasValue && user.value == null;
    return ref.read(appLockProvider).enabled && !signedOut;
  }

  bool get _locked => _protects && ref.read(appLockProvider).locked;

  @override
  void initState() {
    super.initState();
    final now = WidgetsBinding.instance.lifecycleState;
    _inFront = now == null || now == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Losing the focus only covers the app: a system dialog does it too, and
    // the picture for the recent apps is taken around then.
    setState(() => _inFront = state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.hidden) {
      if (_lock.asking) {
        _leftWhileAsking = true;
      } else {
        _askAlone = true;
      }
      _lock.leave();
      // The system stops asking for frames now, and on the way back it would
      // show the last one for a moment.
      SchedulerBinding.instance.scheduleForcedFrame();
    }
  }

  /// Back while locked leaves the app, not the page underneath.
  @override
  Future<bool> didPopRoute() async {
    if (!_locked) return false;
    await SystemNavigator.pop();
    return true;
  }

  Future<void> _askIfNeeded() async {
    if (!mounted || !_inFront || !_askAlone || !_locked) return;
    if (!ref.read(appLockProvider).loaded || _lock.asking) return;
    _askAlone = false;
    _leftWhileAsking = false;
    final outcome = await _lock.unlock();
    if (outcome == AuthOutcome.interrupted && _leftWhileAsking) {
      _askAlone = true;
      await _askIfNeeded();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(deviceAuthProvider) == null) return widget.child;
    ref
      ..watch(appLockProvider)
      ..watch(authUserProvider);
    final locked = _locked;
    final covered = locked || (_protects && !_inFront);
    if (locked) {
      SchedulerBinding.instance.addPostFrameCallback(
        (_) => unawaited(_askIfNeeded()),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        // Not painted, touched nor read aloud, but as the user left it.
        Offstage(
          offstage: covered,
          child: TickerMode(
            enabled: !locked,
            child: ExcludeFocus(excluding: locked, child: widget.child),
          ),
        ),
        if (covered) LockScreen(locked: locked),
      ],
    );
  }
}
