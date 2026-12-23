import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/fitness/presentation/weight_sheet.dart';
import 'package:ordo/features/home_widgets/domain/home_widgets.dart';
import 'package:ordo/features/home_widgets/presentation/home_widget_providers.dart';
import 'package:ordo/features/lock/presentation/lock_providers.dart';

/// Takes the user where they tapped on a widget, once the app is unlocked.
class WidgetOpener extends ConsumerStatefulWidget {
  const WidgetOpener({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<WidgetOpener> createState() => _WidgetOpenerState();
}

class _WidgetOpenerState extends ConsumerState<WidgetOpener> {
  AppLifecycleListener? _lifecycle;
  WidgetTarget? _target;

  @override
  void initState() {
    super.initState();
    if (ref.read(homeWidgetsProvider) == null) return;
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_take()));
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_take()));
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  Future<void> _take() async {
    try {
      final target = await ref.read(homeWidgetsProvider)?.takeOpened();
      if (!mounted) return;
      // Coming back without a widget forgets the one left at the lock.
      _target = target;
      _open();
    } on Exception catch (e) {
      // Ordo is open all the same.
      debugPrint('Widget opener: ${e.runtimeType}');
    }
  }

  void _open() {
    final target = _target;
    if (target == null || ref.read(appLockProvider).locked) return;
    _target = null;
    // A form left halfway stays as it was.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    switch (target) {
      case WidgetTarget.home:
        context.go(AppRoutes.home);
      case WidgetTarget.expense:
        _over(
          AppRoutes.home,
          (context) => showAddTransactionSheet(
            context,
            direction: TransactionDirection.expense,
          ),
        );
      case WidgetTarget.water:
        context.go(AppRoutes.fitnessFood);
      case WidgetTarget.level:
        context.go(AppRoutes.level);
      case WidgetTarget.sleep:
        context.go(AppRoutes.fitnessSleep);
      case WidgetTarget.progress:
        context.go(AppRoutes.fitnessProgress);
      case WidgetTarget.weight:
        _over(AppRoutes.fitness, showWeightSheet);
    }
  }

  /// Opens a form over a page of its module, so that it has its colors.
  void _over(String page, Future<void> Function(BuildContext) form) {
    context.go(page);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(form(context));
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      appLockProvider.select((lock) => lock.locked),
      (_, _) => _open(),
    );
    return widget.child;
  }
}
