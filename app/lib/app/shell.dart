import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/app_footer.dart';
import 'package:ordo/app/ui/ordo_logo.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/data/sync/sync_engine.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/gamification/presentation/level_avatar.dart';
import 'package:ordo/features/planning/presentation/month_close_celebration.dart';
import 'package:ordo/features/updates/presentation/update_prompt.dart';

/// Width from which the app shows a side bar instead of a bottom bar.
const double wideLayout = 640;

/// Width from which the side bar has names, not only icons.
const double fullSideBar = 1100;

/// Widest the page content grows on big screens; it stays centered.
const double maxContentWidth = 1840;

/// The same for the reports, whose many cards fill a whole big screen.
const double maxReportWidth = 2480;

/// A section of the app; it may hold several pages (its tabs).
class _Dest {
  const _Dest(
    this.paths,
    this.label,
    this.icon,
    this.selectedIcon, {
    this.parent,
  });

  /// The first one opens when the section is chosen.
  final List<String> paths;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// Section it is reached from on phones, whose bar has no room for it.
  final String? parent;
}

const _destinations = [
  _Dest(
    [AppRoutes.home, AppRoutes.pending],
    'Inicio',
    Icons.home_outlined,
    Icons.home_rounded,
  ),
  _Dest(
    [AppRoutes.movements],
    'Movimientos',
    Icons.receipt_long_outlined,
    Icons.receipt_long,
  ),
  _Dest(
    [AppRoutes.accounts, AppRoutes.loans],
    'Cuentas',
    Icons.account_balance_outlined,
    Icons.account_balance,
  ),
  _Dest(
    [AppRoutes.reports],
    'Reportes',
    Icons.insights_outlined,
    Icons.insights,
    parent: AppRoutes.movements,
  ),
  _Dest(
    [
      AppRoutes.budget,
      AppRoutes.recurring,
      AppRoutes.goals,
      AppRoutes.monthClose,
    ],
    'Plan',
    Icons.track_changes_outlined,
    Icons.track_changes,
  ),
  _Dest(
    [AppRoutes.advisor],
    'Chat',
    Icons.chat_bubble_outline,
    Icons.chat_bubble,
    parent: AppRoutes.home,
  ),
];

/// The sections of the phone's bar.
final List<_Dest> _phoneDestinations = [
  for (final d in _destinations)
    if (d.parent == null) d,
];

/// Navigation frame around the signed-in screens.
class AppShell extends StatelessWidget {
  const AppShell({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    // -1 on the settings, which open from the profile.
    final wide = width >= wideLayout;
    var index = _destinations.indexWhere((d) => d.paths.contains(location));
    if (!wide && index >= 0) {
      final path = _destinations[index].parent ?? location;
      index = _phoneDestinations.indexWhere((d) => d.paths.contains(path));
    }
    // Its place, and the bar's, is for the page while writing.
    final writing = MediaQuery.viewInsetsOf(context).bottom > 0;
    // The bars live outside the pages' Scaffolds; ink needs a Material.
    return Material(
      type: MaterialType.transparency,
      child: MonthCloseWatcher(
        child: UpdateWatcher(
          quiet: location == AppRoutes.home,
          child: wide
              ? Row(
                  children: [
                    _SideBar(
                      index: index,
                      full: width >= fullSideBar,
                      inSettings: location == AppRoutes.settings,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: MediaQuery.removePadding(
                              context: context,
                              removeBottom: true,
                              child: Align(
                                alignment: Alignment.topCenter,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: location == AppRoutes.reports
                                        ? maxReportWidth
                                        : maxContentWidth,
                                  ),
                                  child: child,
                                ),
                              ),
                            ),
                          ),
                          if (!writing) const AppFooter(),
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    Expanded(
                      child: MediaQuery.removePadding(
                        context: context,
                        removeBottom: true,
                        child: child,
                      ),
                    ),
                    if (!writing) ...[
                      // The bar below keeps clear of the system's buttons.
                      MediaQuery.removePadding(
                        context: context,
                        removeBottom: true,
                        child: const AppFooter(),
                      ),
                      _BottomBar(index: index),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

class _SideBar extends ConsumerWidget {
  const _SideBar({
    required this.index,
    required this.full,
    required this.inSettings,
  });

  final int index;

  /// With names; otherwise only icons.
  final bool full;
  final bool inSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(profileProvider).value?.displayName ?? '';
    return Container(
      width: full ? 232 : 76,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: OrdoColors.glassBorder)),
      ),
      child: SafeArea(
        right: false,
        // Scrolls when the window is too short for the menu.
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: full ? 16 : 12,
                  vertical: OrdoSpace.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (full)
                      const Padding(
                        padding: EdgeInsets.only(left: 10),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: OrdoLockup(size: 30),
                        ),
                      )
                    else
                      const Center(child: OrdoMark(size: 34)),
                    const SizedBox(height: OrdoSpace.md),
                    for (final (i, d) in _destinations.indexed)
                      _SideItem(dest: d, selected: i == index, full: full),
                    const Spacer(),
                    const SizedBox(height: OrdoSpace.sm),
                    SyncNotice(compact: !full),
                    _ProfileButton(name: name, full: full, on: inSettings),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({
    required this.dest,
    required this.selected,
    required this.full,
  });

  final _Dest dest;
  final bool selected;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final color = selected ? OrdoColors.accent : OrdoColors.textMuted;
    final radius = BorderRadius.circular(OrdoRadius.md);
    final icon = Icon(
      selected ? dest.selectedIcon : dest.icon,
      size: 21,
      color: color,
    );
    final item = Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        button: true,
        selected: selected,
        label: full ? null : dest.label,
        child: Material(
          color: selected
              ? OrdoColors.glass
              : OrdoColors.glass.withValues(alpha: 0),
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: () => context.go(dest.paths.first),
            child: SizedBox(
              height: 46,
              child: full
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          icon,
                          const SizedBox(width: 12),
                          Text(
                            dest.label,
                            style: sora(
                              14,
                              selected ? FontWeight.w600 : FontWeight.w500,
                            ).copyWith(color: color),
                          ),
                        ],
                      ),
                    )
                  : Center(child: icon),
            ),
          ),
        ),
      ),
    );
    return full
        ? item
        : Tooltip(
            message: dest.label,
            excludeFromSemantics: true,
            child: item,
          );
  }
}

/// The user's photo with the level ring; opens the profile and settings.
class _ProfileButton extends StatelessWidget {
  const _ProfileButton({
    required this.name,
    required this.full,
    required this.on,
  });

  final String name;
  final bool full;
  final bool on;

  @override
  Widget build(BuildContext context) {
    if (!full) return const Center(child: LevelAvatar());
    final radius = BorderRadius.circular(OrdoRadius.md);
    return Material(
      color: on ? OrdoColors.glass : OrdoColors.glass.withValues(alpha: 0),
      borderRadius: radius,
      child: InkWell(
        key: const Key('shell.profile'),
        borderRadius: radius,
        onTap: () => context.go(AppRoutes.settings),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              const LevelAvatar(size: 40, button: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? 'Tu perfil' : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const LevelLine(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Phone navigation: the four sections and a "+" in the middle that
/// registers a movement.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) {
    Widget tab(int i) {
      final d = _phoneDestinations[i];
      return Expanded(
        child: _BarItem(
          label: d.label,
          icon: i == index ? d.selectedIcon : d.icon,
          selected: i == index,
          onTap: () => context.go(d.paths.first),
        ),
      );
    }

    return Material(
      color: OrdoColors.card,
      shape: Border(top: BorderSide(color: OrdoColors.glassBorder)),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 68,
          child: Row(
            children: [
              tab(0),
              tab(1),
              Expanded(
                child: Center(
                  child: IconButton.filled(
                    key: const Key('shell.add'),
                    tooltip: 'Registrar movimiento',
                    style: IconButton.styleFrom(
                      backgroundColor: OrdoColors.accent,
                      foregroundColor: OrdoColors.onAccent,
                      fixedSize: const Size.square(50),
                    ),
                    onPressed: () =>
                        unawaited(showAddTransactionSheet(context)),
                    icon: const Icon(Icons.add, size: 26),
                  ),
                ),
              ),
              tab(2),
              tab(3),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? OrdoColors.accent : OrdoColors.textMuted;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 23, color: color),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: sora(
                  11,
                  selected ? FontWeight.w700 : FontWeight.w500,
                ).copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// [SyncStatusChip] only while there is something to say: syncing or
/// without a connection.
class SyncNotice extends ConsumerWidget {
  const SyncNotice({this.compact = false, super.key});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phase = ref.watch(syncPhaseProvider).value ?? SyncPhase.idle;
    return phase == SyncPhase.idle
        ? const SizedBox.shrink()
        : SyncStatusChip(compact: compact);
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
        borderRadius: BorderRadius.circular(OrdoRadius.full),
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
