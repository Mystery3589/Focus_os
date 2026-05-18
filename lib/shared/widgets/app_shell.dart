import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../config/theme.dart';
import '../providers/user_provider.dart';
import '../services/drive_sync_service.dart';

class AppShell extends ConsumerStatefulWidget {
  final Widget child;
  final String currentRoute;

  const AppShell({super.key, required this.child, required this.currentRoute});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with WidgetsBindingObserver {
  Timer? _drivePoll;

  bool get _isTestEnv {
    // Avoid importing flutter_test into lib/ code.
    final name = WidgetsBinding.instance.runtimeType.toString();
    return name.contains('TestWidgetsFlutterBinding') || name.contains('AutomatedTestWidgetsFlutterBinding');
  }

  bool _isDesktopLike() {
    if (kIsWeb) return true;
    switch (defaultTargetPlatform) {
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
        return true;
      case TargetPlatform.android:
      case TargetPlatform.iOS:
      case TargetPlatform.fuchsia:
        return false;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    if (_isTestEnv) return;

    // Poll Drive periodically so uploads on other devices are pulled in.
    _drivePoll = Timer.periodic(const Duration(seconds: 20), (_) {
      unawaited(ref.read(userProvider.notifier).syncFromDriveIfRemoteNewer());
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(userProvider.notifier).syncFromDriveIfRemoteNewer());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _drivePoll?.cancel();
    _drivePoll = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(userProvider.notifier).syncFromDriveIfRemoteNewer());
    }

    // Try to push pending Drive auto-uploads before the app backgrounds.
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      unawaited(DriveSyncService.instance.flushPendingAutoUploadLatest());
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = ref.watch(userProvider.select((u) => u.ui));
    final w = MediaQuery.of(context).size.width;
    final isWide = w >= 980;
    final desktopLike = _isDesktopLike();

    final pref = ui.desktopNav.trim().toLowerCase();
    final wantsSidebar = pref == 'sidebar' || (pref == 'auto' && desktopLike);
    final wantsBottom = pref == 'bottom';

    final useSidebar = desktopLike && isWide && wantsSidebar && !wantsBottom;

    final Widget shell = useSidebar
        ? FocusTraversalGroup(
            policy: OrderedTraversalPolicy(),
            child: Scaffold(
              body: Row(
                children: [
                  FocusTraversalOrder(
                    order: const NumericFocusOrder(1),
                    child: _buildSidebarNav(context),
                  ),
                  FocusTraversalOrder(
                    order: const NumericFocusOrder(2),
                    child: Expanded(child: widget.child),
                  ),
                ],
              ),
            ),
          )
        : FocusTraversalGroup(
            policy: OrderedTraversalPolicy(),
            child: Scaffold(
              body: FocusTraversalOrder(
                order: const NumericFocusOrder(1),
                child: widget.child,
              ),
              bottomNavigationBar: FocusTraversalOrder(
                order: const NumericFocusOrder(2),
                child: _buildBottomNav(context),
              ),
            ),
          );

    return shell;
  }

  Widget _buildSidebarNav(BuildContext context) {
    final items = _navItems();

    int currentIndex = items.indexWhere((item) {
      if (item.route == '/') return widget.currentRoute == '/';
      return widget.currentRoute == item.route || widget.currentRoute.startsWith('${item.route}/');
    });
    if (currentIndex == -1) currentIndex = 0;

    final w = MediaQuery.of(context).size.width;
    final extended = w >= 1280;
    final compact = Theme.of(context).extension<AppUiDensity>()?.compact ?? false;
    final sidebarWidth = extended ? (compact ? 236.0 : 252.0) : (compact ? 80.0 : 86.0);

    Widget navItem(int index, _NavItem item) {
      final isActive = index == currentIndex;

      final tile = _ShellNavTile(
        style: _ShellNavTileStyle.sidebar,
        icon: item.icon,
        label: item.label,
        isActive: isActive,
        extended: extended,
        onTap: () => context.go(item.route),
      );

      if (extended) return tile;

      return Tooltip(
        message: item.label,
        excludeFromSemantics: true,
        waitDuration: const Duration(milliseconds: 450),
        child: tile,
      );
    }

    return SafeArea(
      right: false,
      child: Container(
        width: sidebarWidth,
        decoration: BoxDecoration(
          color: AppTheme.cardBg,
          border: Border(
            right: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.45)),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(compact ? 10 : 12, compact ? 10 : 12, compact ? 10 : 12, compact ? 8 : 10),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12, vertical: compact ? 9 : 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.45)),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppTheme.background.withValues(alpha: 0.35),
                      AppTheme.background.withValues(alpha: 0.15),
                    ],
                  ),
                ),
                child: Row(
                  mainAxisAlignment: extended ? MainAxisAlignment.start : MainAxisAlignment.center,
                  children: [
                    const Icon(LucideIcons.hexagon, color: AppTheme.primary, size: 18),
                    if (extended) ...[
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'DISCIPLO',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            Expanded(
              child: ListView.separated(
                padding: EdgeInsets.fromLTRB(compact ? 10 : 12, compact ? 4 : 6, compact ? 10 : 12, compact ? 10 : 12),
                itemCount: items.length,
                separatorBuilder: (_, index) => SizedBox(height: compact ? 4 : 6),
                itemBuilder: (context, index) {
                  return FocusTraversalOrder(
                    order: NumericFocusOrder(index.toDouble()),
                    child: navItem(index, items[index]),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomNav(BuildContext context) {
    final items = _navItems();
    final compact = Theme.of(context).extension<AppUiDensity>()?.compact ?? false;

    int currentIndex = items.indexWhere((item) {
      if (item.route == '/') return widget.currentRoute == '/';
      return widget.currentRoute == item.route || widget.currentRoute.startsWith('${item.route}/');
    });
    if (currentIndex == -1) currentIndex = 0;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        border: Border(
          top: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.3)),
        ),
        // Avoid painting a shadow over the page content above the navbar.
        // The glow/shadow made the Missions list look like it was being covered.
      ),
      child: SafeArea(
        child: Container(
          constraints: BoxConstraints(maxHeight: compact ? 62 : 70),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: compact ? 6.0 : 8.0, vertical: compact ? 6.0 : 8.0),
            child: IntrinsicHeight(
              child: Row(
                children: items.asMap().entries.map((entry) {
                  final index = entry.key;
                  final item = entry.value;
                  final isActive = index == currentIndex;

                  return Padding(
                    padding: EdgeInsets.symmetric(horizontal: compact ? 3.0 : 4.0),
                    child: FocusTraversalOrder(
                      order: NumericFocusOrder(index.toDouble()),
                      child: _ShellNavTile(
                        style: _ShellNavTileStyle.bottom,
                        icon: item.icon,
                        label: item.label,
                        isActive: isActive,
                        extended: true,
                        onTap: () => context.go(item.route),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _ShellNavTileStyle {
  sidebar,
  bottom,
}

class _ShellNavTile extends StatefulWidget {
  final _ShellNavTileStyle style;
  final IconData icon;
  final String label;
  final bool isActive;
  final bool extended;
  final VoidCallback onTap;

  const _ShellNavTile({
    required this.style,
    required this.icon,
    required this.label,
    required this.isActive,
    required this.extended,
    required this.onTap,
  });

  @override
  State<_ShellNavTile> createState() => _ShellNavTileState();
}

class _ShellNavTileState extends State<_ShellNavTile> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final compact = Theme.of(context).extension<AppUiDensity>()?.compact ?? false;
    final active = widget.isActive || _hovered || _focused;

    final baseBg = widget.isActive
        ? AppTheme.primary.withValues(alpha: 0.12)
        : Colors.transparent;
    final bg = active
        ? AppTheme.primary.withValues(alpha: widget.isActive ? 0.14 : 0.09)
        : baseBg;

    final border = active
        ? AppTheme.primary.withValues(alpha: widget.isActive ? 0.35 : 0.22)
        : (widget.isActive ? AppTheme.primary.withValues(alpha: 0.28) : Colors.transparent);

    final iconColor = widget.isActive ? AppTheme.primary : (active ? AppTheme.textPrimary : AppTheme.textSecondary);
    final textColor = widget.isActive ? AppTheme.primary : (active ? AppTheme.textPrimary : AppTheme.textSecondary);

    final radius = widget.style == _ShellNavTileStyle.sidebar ? 14.0 : 12.0;
    final padding = widget.style == _ShellNavTileStyle.sidebar
      ? EdgeInsets.symmetric(horizontal: compact ? 10 : 12, vertical: compact ? 8 : 10)
      : EdgeInsets.symmetric(horizontal: compact ? 12 : 14, vertical: compact ? 4 : 6);

    final shadow = active
        ? [
            BoxShadow(
              color: AppTheme.primary.withValues(alpha: widget.isActive ? 0.14 : 0.10),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ]
        : null;

    Widget child;
    if (widget.style == _ShellNavTileStyle.bottom) {
      child = Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(widget.icon, size: 20, color: iconColor),
          SizedBox(height: compact ? 1 : 2),
          Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 8.5 : 9,
              color: textColor,
              fontWeight: widget.isActive ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      );
    } else {
      child = Row(
        mainAxisAlignment: widget.extended ? MainAxisAlignment.start : MainAxisAlignment.center,
        children: [
          Icon(widget.icon, size: 20, color: iconColor),
          if (widget.extended) ...[
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textColor,
                  fontSize: 13,
                  fontWeight: widget.isActive ? FontWeight.w800 : FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ],
        ],
      );
    }

    return FocusableActionDetector(
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      mouseCursor: SystemMouseCursors.click,
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (intent) {
            widget.onTap();
            return null;
          },
        ),
      },
      child: Semantics(
        container: true,
        button: true,
        focusable: true,
        focused: _focused,
        label: widget.label,
        selected: widget.isActive,
        child: AnimatedScale(
          duration: disableAnimations ? Duration.zero : const Duration(milliseconds: 110),
          scale: disableAnimations ? 1.0 : (_pressed ? 0.985 : 1.0),
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (v) => setState(() => _pressed = v),
            borderRadius: BorderRadius.circular(radius),
            overlayColor: WidgetStateProperty.all(AppTheme.primary.withValues(alpha: _pressed ? 0.12 : 0.06)),
            child: AnimatedContainer(
              duration: disableAnimations ? Duration.zero : AppTheme.motionFast,
              padding: padding,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(color: border),
                boxShadow: shadow,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

List<_NavItem> _navItems() {
  return [
    _NavItem(icon: LucideIcons.home, label: 'Home', route: '/'),
    _NavItem(icon: LucideIcons.target, label: 'Missions', route: '/quests'),
    _NavItem(icon: LucideIcons.focus, label: 'Focus', route: '/focus'),
    _NavItem(icon: LucideIcons.calendarDays, label: 'Calendar', route: '/calendar'),
    _NavItem(icon: LucideIcons.wallet, label: 'Finance', route: '/finance'),
    _NavItem(icon: LucideIcons.checkSquare, label: 'Habits', route: '/habits'),
    _NavItem(icon: LucideIcons.book, label: 'Doctrine', route: '/doctrine'),
    _NavItem(icon: LucideIcons.lineChart, label: 'Analytics', route: '/stats'),
    _NavItem(icon: LucideIcons.bookOpen, label: 'Skills', route: '/skills'),
    _NavItem(icon: LucideIcons.settings, label: 'Settings', route: '/settings'),
  ];
}

class _NavItem {
  final IconData icon;
  final String label;
  final String route;

  _NavItem({required this.icon, required this.label, required this.route});
}
