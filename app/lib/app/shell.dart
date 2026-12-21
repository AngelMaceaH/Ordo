import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/ordo_logo.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/data/sync/sync_engine.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';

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
                Expanded(child: child),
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
          left: 16,
          right: 16,
          bottom: 12 + MediaQuery.paddingOf(context).bottom,
          child: _BottomBar(index: _index),
        ),
      ],
    );
  }
}

class _SideBar extends ConsumerWidget {
  const _SideBar({required this.index});

  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(profileProvider).value?.displayName ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 0, 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            width: 232,
            padding: const EdgeInsets.fromLTRB(14, 22, 14, 14),
            decoration: BoxDecoration(
              color: OrdoColors.glass,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: OrdoColors.glassBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OrdoLockup(size: 34, animate: true),
                  ),
                ),
                const SizedBox(height: 32),
                for (final (i, d) in _destinations.indexed.take(
                  _destinations.length - 1,
                ))
                  _SideItem(dest: d, selected: i == index),
                const Spacer(),
                _SideItem(
                  dest: _destinations.last,
                  selected: index == _destinations.length - 1,
                ),
                const SizedBox(height: 12),
                const SyncStatusChip(),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  decoration: BoxDecoration(
                    color: OrdoColors.glass,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: OrdoColors.indigo,
                        child: Text(
                          name.isEmpty ? '·' : name.characters.first,
                          style: sora(13, FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          name,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cerrar sesión',
                        icon: const Icon(Icons.logout, size: 18),
                        onPressed: () =>
                            ref.read(authRepositoryProvider).signOut(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: () => context.go(widget.dest.path),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: selected
                  ? LinearGradient(
                      colors: [
                        OrdoColors.indigo.withValues(alpha: 0.9),
                        OrdoColors.indigo.withValues(alpha: 0.45),
                      ],
                    )
                  : null,
              color: selected
                  ? null
                  : (_hover ? OrdoColors.glass : Colors.transparent),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: OrdoColors.indigo.withValues(alpha: 0.45),
                        blurRadius: 18,
                      ),
                    ]
                  : null,
            ),
            child: Row(
              children: [
                Icon(
                  selected ? widget.dest.selectedIcon : widget.dest.icon,
                  size: 20,
                  color: color,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.dest.label,
                    style: Theme.of(
                      context,
                    ).textTheme.titleSmall?.copyWith(color: color),
                  ),
                ),
                AnimatedScale(
                  scale: selected ? 1 : 0,
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutBack,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: OrdoColors.mint,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(26),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
      child: Container(
        height: 64,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: OrdoColors.ink.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: OrdoColors.glassBorder),
        ),
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth / _destinations.length;
            return Stack(
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  left: w * index,
                  width: w,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    decoration: BoxDecoration(
                      color: OrdoColors.indigo,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: OrdoColors.indigo.withValues(alpha: 0.5),
                          blurRadius: 16,
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final (i, d) in _destinations.indexed)
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => context.go(d.path),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                i == index ? d.selectedIcon : d.icon,
                                size: 20,
                                color: i == index
                                    ? Colors.white
                                    : OrdoColors.textMuted,
                              ),
                              // Narrow bars only label the current tab.
                              if (w >= 64 || i == index) ...[
                                const SizedBox(height: 2),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    d.label,
                                    maxLines: 1,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: i == index
                                              ? Colors.white
                                              : OrdoColors.textMuted,
                                        ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

/// Sync state as a small pill; tap to sync now.
class SyncStatusChip extends ConsumerWidget {
  const SyncStatusChip({super.key});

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
              const SizedBox(width: 8),
              Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(color: color),
              ),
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
