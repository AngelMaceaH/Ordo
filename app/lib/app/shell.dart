import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/ordo_logo.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/data/sync/sync_engine.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';

/// Width from which the app shows a side bar instead of a bottom bar.
const double wideLayout = 900;

class _Dest {
  const _Dest(this.path, this.label, this.icon, this.selectedIcon);

  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const _destinations = [
  _Dest(AppRoutes.home, 'Hoy', Icons.wb_twilight_outlined, Icons.wb_twilight),
  _Dest(
    AppRoutes.accounts,
    'Cuentas',
    Icons.account_balance_outlined,
    Icons.account_balance,
  ),
  _Dest(
    AppRoutes.movements,
    'Movimientos',
    Icons.receipt_long_outlined,
    Icons.receipt_long,
  ),
  _Dest(
    AppRoutes.budget,
    'Presupuesto',
    Icons.pie_chart_outline,
    Icons.pie_chart,
  ),
  _Dest(AppRoutes.goals, 'Metas', Icons.flag_outlined, Icons.flag),
  _Dest(
    AppRoutes.loans,
    'Préstamos',
    Icons.handshake_outlined,
    Icons.handshake,
  ),
  // Last: the side bar shows it at the bottom.
  _Dest(
    AppRoutes.settings,
    'Configuración',
    Icons.settings_outlined,
    Icons.settings,
  ),
];

/// Navigation frame around the signed-in screens.
/// Navigation frame around the signed-in screens.
class AppShell extends StatelessWidget {
  const AppShell({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  int get _index {
    final i = _destinations.indexWhere(
      (d) => d.path != AppRoutes.home && location.startsWith(d.path),
    );
    return i < 0 ? 0 : i;
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= wideLayout;
    // The bars live outside the pages' Scaffolds; ink needs a Material.
    return Material(
      type: MaterialType.transparency,
      child: wide
          ? Row(
              children: [
                _SideBar(index: _index),
                Expanded(
                  child: Column(
                    children: [
                      const _TopBar(),
                      Expanded(
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: maxContentWidth,
                            ),
                            child: child,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            )
          : _narrow(context),
    );
  }

  Widget _narrow(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: child),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _BottomBar(index: _index),
        ),
      ],
    );
  }
}

/// Widest the page content grows on big screens; it stays centered.
const double maxContentWidth = 1680;

/// Side panel: solid white by day, frosted glass by night.
class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.radius = 28, this.padding});

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: OrdoColors.card,
        borderRadius: r,
        border: Border.all(color: OrdoColors.glassBorder),
        boxShadow: OrdoColors.isLight
            ? [
                BoxShadow(
                  color: OrdoColors.indigo.withValues(alpha: 0.06),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: child,
    );
    if (OrdoColors.isLight) return box;
    return ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: box,
      ),
    );
  }
}

class _SideBar extends StatelessWidget {
  const _SideBar({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) {
    final last = _destinations.length - 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 0, 16),
      child: _Panel(
        padding: const EdgeInsets.fromLTRB(0, 22, 0, 14),
        child: SizedBox(
          width: 240,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.only(left: 22),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OrdoLockup(size: 34, animate: true),
                ),
              ),
              const SizedBox(height: 28),
              const _SectionLabel('Menú'),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    for (final (i, d) in _destinations.indexed.take(last))
                      _SideItem(dest: d, selected: i == index),
                  ],
                ),
              ),
              const _SectionLabel('General'),
              _SideItem(dest: _destinations.last, selected: index == last),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(26, 0, 14, 8),
    child: Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: OrdoColors.textFaint,
        letterSpacing: 1.4,
      ),
    ),
  );
}

class _SideItem extends StatefulWidget {
  const _SideItem({required this.dest, required this.selected});

  final _Dest dest;
  final bool selected;

  @override
  State<_SideItem> createState() => _SideItemState();
}

class _SideItemState extends State<_SideItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final color = selected ? OrdoColors.text : OrdoColors.textMuted;
    final accent = OrdoColors.isLight ? OrdoColors.indigo : OrdoColors.mint;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => context.go(widget.dest.path),
        child: SizedBox(
          height: 50,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Bar on the panel's edge marks the current page.
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                width: 4,
                margin: EdgeInsets.symmetric(vertical: selected ? 10 : 25),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(4),
                  ),
                ),
              ),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.fromLTRB(10, 3, 14, 3),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: selected
                        ? accent.withValues(alpha: 0.1)
                        : (_hover
                              ? OrdoColors.text.withValues(alpha: 0.05)
                              : Colors.transparent),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        selected ? widget.dest.selectedIcon : widget.dest.icon,
                        size: 20,
                        color: selected ? accent : color,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.dest.label,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: color,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bar above the pages on wide screens: today's date, sync state, the
/// light/dark switch and the profile.
class _TopBar extends ConsumerWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(profileProvider).value?.displayName ?? '';
    final mode = ref.watch(appearanceProvider);
    final date = DateFormat("EEEE d 'de' MMMM", 'es').format(DateTime.now());
    final initials = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w.characters.first.toUpperCase())
        .join();
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 16, 28, 0),
      child: Row(
        children: [
          _Panel(
            radius: 99,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.calendar_today_outlined,
                  size: 15,
                  color: OrdoColors.textMuted,
                ),
                const SizedBox(width: 8),
                Text(
                  toBeginningOfSentenceCase(date),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ],
            ),
          ),
          const Spacer(),
          const SyncStatusChip(),
          const SizedBox(width: 10),
          Tooltip(
            message: 'Apariencia: ${mode.label}. Toca para cambiar.',
            child: _Panel(
              radius: 99,
              child: InkWell(
                key: const Key('shell.appearance'),
                customBorder: const CircleBorder(),
                onTap: () =>
                    ref.read(appearanceProvider.notifier).set(mode.next),
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: Icon(mode.icon, size: 19, color: OrdoColors.text),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          _Panel(
            radius: 99,
            padding: const EdgeInsets.fromLTRB(5, 5, 6, 5),
            child: PopupMenuButton<void>(
              tooltip: 'Tu perfil',
              position: PopupMenuPosition.under,
              itemBuilder: (_) => [
                PopupMenuItem(
                  onTap: () => context.go(AppRoutes.settings),
                  child: const Text('Configuración'),
                ),
                PopupMenuItem(
                  onTap: () => ref.read(authRepositoryProvider).signOut(),
                  child: const Text('Cerrar sesión'),
                ),
              ],
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: OrdoColors.indigo.withValues(
                      alpha: OrdoColors.isLight ? 0.12 : 1,
                    ),
                    child: Text(
                      initials.isEmpty ? '·' : initials,
                      style: sora(12, FontWeight.w700).copyWith(
                        color: OrdoColors.isLight
                            ? OrdoColors.indigo
                            : Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Text(
                      name.isEmpty ? 'Tu perfil' : name,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  Icon(
                    Icons.expand_more,
                    size: 18,
                    color: OrdoColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Phone navigation, banking-app style: four tabs and a raised "+" in the
/// middle that registers a movement. "Más" holds the rest of the pages.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index});

  /// Index into [_destinations] of the current page.
  final int index;

  static const List<String> _tabs = [AppRoutes.home, AppRoutes.movements];
  static const List<String> _tabsRight = [AppRoutes.accounts];

  @override
  Widget build(BuildContext context) {
    final current = _destinations[index].path;
    final inMore = ![..._tabs, ..._tabsRight].contains(current);
    final bottom = MediaQuery.paddingOf(context).bottom;
    Widget tab(String path) {
      final d = _destinations.firstWhere((d) => d.path == path);
      return _BarItem(
        label: d.path == AppRoutes.home ? 'Inicio' : d.label,
        icon: current == path ? d.selectedIcon : d.icon,
        selected: current == path,
        onTap: () => context.go(path),
      );
    }

    final bar = Container(
      height: 66 + bottom,
      padding: EdgeInsets.only(bottom: bottom),
      decoration: BoxDecoration(
        color: OrdoColors.isLight ? Colors.white : OrdoColors.sheet,
        border: Border(top: BorderSide(color: OrdoColors.glassBorder)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: [
          for (final p in _tabs) Expanded(child: tab(p)),
          const Expanded(child: SizedBox()),
          for (final p in _tabsRight) Expanded(child: tab(p)),
          Expanded(
            child: _BarItem(
              key: const Key('shell.more'),
              label: 'Más',
              icon: Icons.menu,
              selected: inMore,
              onTap: () => unawaited(_showMore(context, current)),
            ),
          ),
        ],
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        bar,
        Positioned(
          top: -22,
          child: Material(
            key: const Key('shell.add'),
            shape: const CircleBorder(),
            color: OrdoColors.isLight ? OrdoColors.indigo : Colors.white,
            elevation: 6,
            shadowColor: Colors.black38,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => unawaited(showAddTransactionSheet(context)),
              child: SizedBox(
                width: 62,
                height: 62,
                child: Icon(
                  Icons.add,
                  size: 30,
                  color: OrdoColors.isLight
                      ? Colors.white
                      : OrdoColors.palette.heroEnd,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showMore(BuildContext context, String current) =>
      showModalBottomSheet<void>(
        context: context,
        builder: (sheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final d in _destinations)
                  if (![..._tabs, ..._tabsRight].contains(d.path))
                    ListTile(
                      leading: Icon(
                        d.path == current ? d.selectedIcon : d.icon,
                        color: d.path == current ? OrdoColors.mint : null,
                      ),
                      title: Text(d.label),
                      selected: d.path == current,
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.of(sheet).pop();
                        context.go(d.path);
                      },
                    ),
              ],
            ),
          ),
        ),
      );
}

class _BarItem extends StatelessWidget {
  const _BarItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? OrdoColors.text : OrdoColors.textFaint;
    return InkWell(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 24, color: color),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sync state as a small pill; tap to sync now.
class SyncStatusChip extends ConsumerWidget {
  const SyncStatusChip({this.compact = false, super.key});

  /// Only the icon (phone headers).
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phase = ref.watch(syncPhaseProvider).value ?? SyncPhase.idle;
    final (icon, label, color) = switch (phase) {
      SyncPhase.idle => (
        Icons.cloud_done_outlined,
        'Sincronizado',
        OrdoColors.mint,
      ),
      SyncPhase.syncing => (
        Icons.sync,
        'Sincronizando…',
        OrdoColors.indigoLight,
      ),
      SyncPhase.failed => (
        Icons.cloud_off_outlined,
        'Sin conexión',
        OrdoColors.warning,
      ),
    };
    return Tooltip(
      message: phase == SyncPhase.failed
          ? 'Tus datos están guardados en este dispositivo.'
          : 'Toca para sincronizar',
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: () => ref.read(syncControllerProvider).syncNow(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Spin(
                spinning: phase == SyncPhase.syncing,
                child: Icon(icon, size: 16, color: color),
              ),
              if (!compact) ...[
                const SizedBox(width: 8),
                Text(
                  label,
                  style: Theme.of(
                    context,
                  ).textTheme.labelMedium?.copyWith(color: color),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Spin extends StatefulWidget {
  const _Spin({required this.spinning, required this.child});

  final bool spinning;
  final Widget child;

  @override
  State<_Spin> createState() => _SpinState();
}

class _SpinState extends State<_Spin> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_Spin old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.spinning) {
      unawaited(_c.repeat());
    } else {
      _c.reset();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RotationTransition(turns: _c, child: widget.child);
}
