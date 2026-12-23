import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/module.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/app_footer.dart';
import 'package:ordo/app/ui/module_menu.dart';
import 'package:ordo/app/ui/module_switcher.dart';
import 'package:ordo/app/ui/ordo_logo.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/data/sync/sync_engine.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/fitness/presentation/reminder_providers.dart';
import 'package:ordo/features/fitness/presentation/sleep_detection.dart';
import 'package:ordo/features/fitness/presentation/weight_sheet.dart';
import 'package:ordo/features/gamification/presentation/level_avatar.dart';
import 'package:ordo/features/gamification/presentation/xp_watcher.dart';
import 'package:ordo/features/home_widgets/presentation/widget_opener.dart';
import 'package:ordo/features/life/presentation/goal_sheet.dart';
import 'package:ordo/features/planning/presentation/month_close_celebration.dart';
import 'package:ordo/features/rewards/presentation/reward_sheet.dart';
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

const _financeSections = [
  _Dest(
    [AppRoutes.home, AppRoutes.pending, AppRoutes.payday],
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
];

const _fitnessSections = [
  _Dest(
    [AppRoutes.fitness],
    'Hoy',
    Icons.check_circle_outline,
    Icons.check_circle,
  ),
  _Dest(
    [AppRoutes.fitnessTraining],
    'Ejercicio',
    Icons.directions_run_outlined,
    Icons.directions_run,
  ),
  _Dest(
    [AppRoutes.fitnessSleep],
    'Sueño',
    Icons.bedtime_outlined,
    Icons.bedtime,
  ),
  _Dest(
    [AppRoutes.fitnessFood],
    'Comida',
    Icons.restaurant_outlined,
    Icons.restaurant,
  ),
  _Dest(
    [AppRoutes.fitnessProgress],
    'Progreso',
    Icons.show_chart,
    Icons.show_chart,
  ),
];

const _xpSections = [
  _Dest(
    [AppRoutes.rewards],
    'Canjear',
    Icons.redeem_outlined,
    Icons.redeem,
  ),
  _Dest(
    [AppRoutes.level],
    'Nivel',
    Icons.military_tech_outlined,
    Icons.military_tech,
  ),
];

const _lifeSections = [
  _Dest(
    [AppRoutes.life],
    'Metas',
    Icons.flag_outlined,
    Icons.flag,
  ),
  _Dest(
    [AppRoutes.lifeDone],
    'Logradas',
    Icons.verified_outlined,
    Icons.verified,
  ),
];

/// In every module. On phones each page has it in its header, and no section
/// of the bar is marked while it is open.
const _chat = _Dest(
  [AppRoutes.advisor],
  'Chat',
  Icons.chat_bubble_outline,
  Icons.chat_bubble,
  parent: AppRoutes.advisor,
);

List<_Dest> _sectionsOf(AppModule module) => [
  ...switch (module) {
    AppModule.finance => _financeSections,
    AppModule.fitness => _fitnessSections,
    AppModule.xp => _xpSections,
    AppModule.life => _lifeSections,
  },
  _chat,
];

/// The sections of the phone's bar.
List<_Dest> _phoneSectionsOf(AppModule module) => [
  for (final d in _sectionsOf(module))
    if (d.parent == null) d,
];

/// What the phone's "+" does in each module.
(String, void Function(BuildContext)) _addIn(AppModule module) =>
    switch (module) {
      AppModule.finance => (
        'Registrar movimiento',
        (context) => unawaited(showAddTransactionSheet(context)),
      ),
      AppModule.fitness => (
        'Registrar peso',
        (context) => unawaited(showWeightSheet(context)),
      ),
      AppModule.xp => (
        'Nueva recompensa',
        (context) => unawaited(showRewardSheet(context)),
      ),
      AppModule.life => (
        'Nueva meta de vida',
        (context) => unawaited(showGoalSheet(context)),
      ),
    };

/// Where there is always a keyboard.
bool get hasShortcuts => defaultTargetPlatform == TargetPlatform.windows;

/// Each combination and what it does, as the settings list them.
const List<(String, String)> keyboardShortcuts = [
  ('Ctrl + N', 'Registrar en el módulo abierto'),
  ('Ctrl + H', 'Ocultar o mostrar los montos'),
  ('Ctrl + 1', 'Control Monetario'),
  ('Ctrl + 2', 'Bienestar'),
  ('Ctrl + 3', 'Recompensas'),
  ('Ctrl + 4', 'Metas de vida'),
];

/// Navigation frame around the signed-in screens, in the colors of the
/// module they belong to.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  /// The settings and the chat keep the module they were opened from.
  late AppModule _module = AppModule.of(widget.location) ?? AppModule.finance;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  /// See [keyboardShortcuts]. Not through the focus: nothing has it until a
  /// field is tapped.
  bool _onKey(KeyEvent event) {
    final keys = HardwareKeyboard.instance;
    if (!hasShortcuts ||
        event is! KeyDownEvent ||
        !keys.isControlPressed ||
        keys.isAltPressed ||
        keys.isShiftPressed ||
        // A window is open.
        !(ModalRoute.of(context)?.isCurrent ?? false)) {
      return false;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.keyN:
        _addIn(_module).$2(context);
      case LogicalKeyboardKey.keyH:
        unawaited(ref.read(hideAmountsProvider.notifier).toggle());
      case LogicalKeyboardKey.digit1:
        context.go(AppRoutes.home);
      case LogicalKeyboardKey.digit2:
        context.go(AppRoutes.fitness);
      case LogicalKeyboardKey.digit3:
        context.go(AppRoutes.rewards);
      case LogicalKeyboardKey.digit4:
        context.go(AppRoutes.life);
      default:
        return false;
    }
    return true;
  }

  @override
  void didUpdateWidget(AppShell old) {
    super.didUpdateWidget(old);
    _module = AppModule.of(widget.location) ?? _module;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    // Signed out: the login has the app's own colors.
    OrdoColors.module = AppModule.finance;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Before anything below reads a color.
    OrdoColors.module = _module;
    final location = widget.location;
    final width = MediaQuery.sizeOf(context).width;
    // -1 on the settings, which open from the profile.
    final wide = width >= wideLayout;
    final sections = _sectionsOf(_module);
    final phoneSections = _phoneSectionsOf(_module);
    var index = sections.indexWhere((d) => d.paths.contains(location));
    if (!wide && index >= 0) {
      final path = sections[index].parent ?? location;
      index = phoneSections.indexWhere((d) => d.paths.contains(path));
    }
    // Its place, and the bar's, is for the page while writing.
    final writing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Theme(
      data: OrdoTheme.of(OrdoColors.palette),
      // The bars live outside the pages' Scaffolds; ink needs a Material.
      child: Material(
        color: OrdoColors.night,
        child: ReminderWatcher(
          child: SleepWatcher(
            child: XpWatcher(
              child: MonthCloseWatcher(
                child: WidgetOpener(
                  child: UpdateWatcher(
                    quiet: location == AppRoutes.home,
                    child: wide
                        ? _wide(width, index, writing: writing)
                        : _phone(index, writing: writing),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _wide(double width, int index, {required bool writing}) => Row(
    children: [
      _SideBar(
        key: ValueKey(_module),
        module: _module,
        index: index,
        full: width >= fullSideBar,
        inSettings: widget.location == AppRoutes.settings,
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
                      maxWidth: widget.location == AppRoutes.reports
                          ? maxReportWidth
                          : maxContentWidth,
                    ),
                    child: widget.child,
                  ),
                ),
              ),
            ),
            if (!writing) const AppFooter(),
          ],
        ),
      ),
    ],
  );

  Widget _phone(int index, {required bool writing}) => Column(
    children: [
      if (!writing)
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: ModuleMenuButton(current: _module),
          ),
        ),
      Expanded(
        child: MediaQuery.removePadding(
          context: context,
          removeTop: !writing,
          removeBottom: true,
          child: widget.child,
        ),
      ),
      if (!writing) ...[
        // The bar below keeps clear of the system's buttons.
        MediaQuery.removePadding(
          context: context,
          removeBottom: true,
          child: const AppFooter(),
        ),
        _BottomBar(key: ValueKey(_module), module: _module, index: index),
      ],
    ],
  );
}

class _SideBar extends ConsumerWidget {
  const _SideBar({
    required this.module,
    required this.index,
    required this.full,
    required this.inSettings,
    super.key,
  });

  final AppModule module;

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
                    ModuleSwitcher(
                      current: module,
                      full: full,
                    ),
                    const SizedBox(height: OrdoSpace.sm),
                    for (final (i, d) in _sectionsOf(module).indexed)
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

/// Phone navigation: the module's sections and a "+" in the middle for what
/// is written down most in it.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.module, required this.index, super.key});

  final AppModule module;
  final int index;

  @override
  Widget build(BuildContext context) {
    final sections = _phoneSectionsOf(module);
    final (addLabel, add) = _addIn(module);
    Widget tab(int i) {
      final d = sections[i];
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
              for (var i = 0; i < sections.length ~/ 2; i++) tab(i),
              Expanded(
                child: Center(
                  child: IconButton.filled(
                    key: const Key('shell.add'),
                    tooltip: addLabel,
                    style: IconButton.styleFrom(
                      backgroundColor: OrdoColors.accent,
                      foregroundColor: OrdoColors.onAccent,
                      fixedSize: const Size.square(50),
                    ),
                    onPressed: () => add(context),
                    icon: const Icon(Icons.add, size: 26),
                  ),
                ),
              ),
              for (var i = sections.length ~/ 2; i < sections.length; i++)
                tab(i),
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
            Padding(
              // The names of five sections never touch.
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  // The whole bar has to fit whatever the size of the letters.
                  textScaler: MediaQuery.textScalerOf(
                    context,
                  ).clamp(maxScaleFactor: 1.15),
                  style: sora(
                    11,
                    selected ? FontWeight.w700 : FontWeight.w500,
                  ).copyWith(color: color),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// [SyncStatusChip] only while there is something to say: syncing, without a
/// connection or with a part the server does not take yet.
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
      SyncPhase.partial => (
        Icons.cloud_upload_outlined,
        'Falta una parte',
        OrdoColors.warning,
      ),
    };
    return Tooltip(
      message: switch (phase) {
        SyncPhase.failed => 'Tus datos están guardados en este dispositivo.',
        SyncPhase.partial =>
          'Lo más nuevo se queda en este dispositivo hasta que el servidor '
              'se actualice.',
        _ => 'Toca para sincronizar',
      },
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
