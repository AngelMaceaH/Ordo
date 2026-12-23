import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/core/money/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _prefKey = 'ordo.hideAmounts';

/// Whether headline amounts show as "••••" (eye button on the home page).
/// Saved on this device.
final hideAmountsProvider = NotifierProvider<HideAmounts, bool>(
  HideAmounts.new,
);

class HideAmounts extends Notifier<bool> {
  @override
  bool build() {
    unawaited(_load());
    return false;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = prefs.getBool(_prefKey) ?? false;
    } on Exception {
      // No storage (tests): amounts stay visible.
    }
  }

  Future<void> toggle() async {
    state = !state;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, state);
    } on Exception {
      // Keeps working for this session.
    }
  }
}

/// Tells everything under it whether the amounts are hidden, so that any
/// widget can write one with [moneyText].
class AmountPrivacy extends ConsumerWidget {
  const AmountPrivacy({required this.child, super.key});

  final Widget child;

  static bool hidden(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Hidden>()?.hidden ?? false;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      _Hidden(hidden: ref.watch(hideAmountsProvider), child: child);
}

class _Hidden extends InheritedWidget {
  const _Hidden({required this.hidden, required super.child});

  final bool hidden;

  @override
  bool updateShouldNotify(_Hidden oldWidget) => oldWidget.hidden != hidden;
}

/// [m] as the user reads it, or dots while the amounts are hidden.
String moneyText(BuildContext context, Money m) => masked(
  m.format(locale: 'es_419'),
  hidden: AmountPrivacy.hidden(context),
  symbol: m.currency.symbol,
);

/// The eye that hides every amount, and shows them again.
class HideAmountsButton extends ConsumerWidget {
  const HideAmountsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hideAmountsProvider);
    return IconButton(
      tooltip: hidden ? 'Mostrar montos' : 'Ocultar montos',
      icon: Icon(
        hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
      ),
      onPressed: () => ref.read(hideAmountsProvider.notifier).toggle(),
    );
  }
}

/// [text] or, when hidden, the currency symbol and four dots.
String masked(String text, {required bool hidden, String symbol = 'L'}) =>
    hidden ? '$symbol ••••' : text;
