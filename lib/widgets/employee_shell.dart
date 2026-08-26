import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../theme/app_colors.dart';
import 'universal_image.dart';
import '../animations/hover_scale_wrapper.dart';
import '../providers/profile_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/employee_ui_provider.dart';
import '../providers/impersonation_provider.dart';
import '../providers/auth_provider.dart';
import 'notifications/notification_drawer.dart';
import 'dashboard_shell.dart' show heroSearchFocusTriggerProvider;
import 'package:project_office/utils/workspace_utils.dart';

class EmployeeShell extends ConsumerStatefulWidget {
  final Widget child;
  const EmployeeShell({super.key, required this.child});

  @override
  ConsumerState<EmployeeShell> createState() => _EmployeeShellState();
}

class _EmployeeShellState extends ConsumerState<EmployeeShell>
    with TickerProviderStateMixin {
  bool _settingsPanelOpen = false;
  bool _notifPanelOpen = false;
  late AnimationController _settingsPanelCtrl;
  late Animation<double> _settingsPanelAnim;
  late AnimationController _notifPanelCtrl;
  late Animation<double> _notifPanelAnim;

  final List<Map<String, dynamic>> _menuItems = [
    {
      'title': 'Dashboard',
      'icon': LucideIcons.layoutDashboard,
      'route': '/employee',
      'badge': null,
    },
    {
      'title': 'My Leads',
      'icon': LucideIcons.headset,
      'route': '/employee/leads',
      'badge': null,
    },
    {
      'title': 'My Projects',
      'icon': LucideIcons.briefcase,
      'route': '/employee/projects',
      'badge': null,
    },
    {
      'title': 'My Tasks',
      'icon': LucideIcons.checkSquare,
      'route': '/employee/tasks',
      'badge': null,
    },
    {
      'title': 'Attendance',
      'icon': LucideIcons.clock,
      'route': '/employee/attendance',
      'badge': null,
    },
    {
      'title': 'Apply Leave',
      'icon': LucideIcons.calendarOff,
      'route': '/employee/leave',
      'badge': null,
    },
    {
      'title': 'Salary',
      'icon': LucideIcons.banknote,
      'route': '/employee/salary',
      'badge': null,
    },
  ];

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleGlobalKey);
    _settingsPanelCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _settingsPanelAnim = CurvedAnimation(
      parent: _settingsPanelCtrl,
      curve: Curves.easeOutCubic,
    );
    _notifPanelCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _notifPanelAnim = CurvedAnimation(
      parent: _notifPanelCtrl,
      curve: Curves.easeOutCubic,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(currentUserProvider.notifier).fetchCurrentUser();
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    _settingsPanelCtrl.dispose();
    _notifPanelCtrl.dispose();
    super.dispose();
  }

  bool _handleGlobalKey(KeyEvent event) {
    if (event is KeyDownEvent) {
      final isControlOrCmd =
          HardwareKeyboard.instance.isControlPressed ||
          HardwareKeyboard.instance.isMetaPressed;

      if (event.logicalKey == LogicalKeyboardKey.escape && _notifPanelOpen) {
        _toggleNotificationPanel();
        return true;
      }

      if (isControlOrCmd && event.logicalKey == LogicalKeyboardKey.keyK) {
        ref.read(heroSearchFocusTriggerProvider.notifier).triggerFocus();
        return true;
      }

      if (isControlOrCmd && event.logicalKey == LogicalKeyboardKey.keyB) {
        ref.read(employeeUiProvider.notifier).toggleCollapsedSidebar();
        return true;
      }
    }
    return false;
  }

  void _toggleSettingsPanel() {
    setState(() => _settingsPanelOpen = !_settingsPanelOpen);
    if (_settingsPanelOpen) {
      _settingsPanelCtrl.forward();
    } else {
      _settingsPanelCtrl.reverse();
    }
  }

  void _toggleNotificationPanel() {
    setState(() => _notifPanelOpen = !_notifPanelOpen);
    if (_notifPanelOpen) {
      _notifPanelCtrl.forward();
    } else {
      _notifPanelCtrl.reverse();
    }
  }

  Duration _animDuration(EmsAnimStyle s) {
    switch (s) {
      case EmsAnimStyle.snappy:
        return const Duration(milliseconds: 150);
      case EmsAnimStyle.none:
        return Duration.zero;
      case EmsAnimStyle.smooth:
        return const Duration(milliseconds: 400);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.of(context).size;
    final isDesktop = size.width >= 1024;
    final profile = ref.watch(employeeProfileProvider);
    final currentUser = ref.watch(currentUserProvider).asData?.value;
    final uiPrefs = ref.watch(employeeUiProvider);
    final notifications = ref.watch(notificationProvider);
    final companySettings = ref.watch(companySettingsProvider);
    final impersonation = ref.watch(impersonationProvider);

    final dynamicName = impersonation.isImpersonating
        ? (impersonation.impersonatedEmployeeName ?? 'Employee')
        : ((currentUser != null && currentUser.name.trim().isNotEmpty)
            ? currentUser.name.trim()
            : profile.name);

    final cleanName = dynamicName.trim();
    final nameWords = cleanName.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final initials = nameWords.isEmpty
        ? 'E'
        : (nameWords.length == 1
            ? nameWords[0][0].toUpperCase()
            : (nameWords[0][0] + nameWords[1][0]).toUpperCase());

    final isSidebarExpanded = !uiPrefs.collapsedSidebar;
    final sidebarWidth = isSidebarExpanded ? 250.0 : 72.0;

    return Scaffold(
      backgroundColor: isDark
          ? AppColors.backgroundDark
          : AppColors.backgroundLight,
      body: Stack(
        children: [
          Row(
            children: [
              // ─── SIDEBAR ──────────────────────────────────────────
              if (isDesktop)
                AnimatedContainer(
                  duration: _animDuration(uiPrefs.animStyle),
                  curve: Curves.easeOutCubic,
                  width: sidebarWidth,
                  margin: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.surfaceDark : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        blurRadius: 24,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.hardEdge,
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    minWidth: sidebarWidth,
                    maxWidth: sidebarWidth,
                    child: Column(
                      children: [
                        // Logo + branding + collapse toggle
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            isSidebarExpanded ? 14 : 8,
                            isSidebarExpanded ? 16 : 12,
                            isSidebarExpanded ? 10 : 8,
                            isSidebarExpanded ? 14 : 12,
                          ),
                          child: !isSidebarExpanded
                              ? Center(
                                  child: Tooltip(
                                    message: 'Expand Sidebar (Ctrl + B)',
                                    child: InkWell(
                                      onTap: () => ref
                                          .read(employeeUiProvider.notifier)
                                          .toggleCollapsedSidebar(),
                                      borderRadius: BorderRadius.circular(12),
                                      child: Padding(
                                        padding: const EdgeInsets.all(4.0),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (companySettings.companyLogoUrl.isNotEmpty)
                                              ClipRRect(
                                                borderRadius: BorderRadius.circular(10),
                                                child: UniversalImage(
                                                  companySettings.companyLogoUrl,
                                                  width: 36,
                                                  height: 36,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (ctx, err, stack) => Icon(
                                                    LucideIcons.boxes,
                                                    color: AppColors.primary,
                                                    size: 24,
                                                  ),
                                                ),
                                              )
                                            else
                                              Icon(
                                                LucideIcons.boxes,
                                                color: AppColors.primary,
                                                size: 24,
                                              ),
                                            const SizedBox(height: 6),
                                            AnimatedRotation(
                                              turns: 0.0,
                                              duration: const Duration(milliseconds: 250),
                                              curve: Curves.easeInOutCubic,
                                              child: Icon(
                                                LucideIcons.chevronRight,
                                                size: 18,
                                                color: isDark
                                                    ? AppColors.textSecondaryDark
                                                    : AppColors.textSecondaryLight,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              : Stack(
                                  children: [
                                    // Top Right Rotate Toggle Button
                                    Positioned(
                                      top: 0,
                                      right: 0,
                                      child: Tooltip(
                                        message: 'Collapse Sidebar (Ctrl + B)',
                                        child: InkWell(
                                          onTap: () => ref
                                              .read(employeeUiProvider.notifier)
                                              .toggleCollapsedSidebar(),
                                          borderRadius: BorderRadius.circular(8),
                                          child: Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: isDark
                                                  ? Colors.white.withValues(alpha: 0.08)
                                                  : Colors.black.withValues(alpha: 0.04),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: AnimatedRotation(
                                              turns: 0.5,
                                              duration: const Duration(milliseconds: 250),
                                              curve: Curves.easeInOutCubic,
                                              child: Icon(
                                                LucideIcons.chevronRight,
                                                size: 18,
                                                color: isDark
                                                    ? AppColors.textSecondaryDark
                                                    : AppColors.textSecondaryLight,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),

                                    // Top Center Vertically Stacked Branding Section
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2.0),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment: CrossAxisAlignment.center,
                                        children: [
                                          // Circular Logo Container
                                          if (companySettings.companyLogoUrl.isNotEmpty)
                                            Container(
                                              width: 105,
                                              height: 105,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: Colors.white,
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black.withValues(alpha: 0.08),
                                                    blurRadius: 10,
                                                    offset: const Offset(0, 3),
                                                  ),
                                                ],
                                              ),
                                              child: ClipOval(
                                                child: UniversalImage(
                                                  companySettings.companyLogoUrl,
                                                  width: 105,
                                                  height: 105,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (ctx, err, stack) => Container(
                                                    width: 105,
                                                    height: 105,
                                                    decoration: const BoxDecoration(
                                                      gradient: AppColors.primaryGradient,
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: const Icon(LucideIcons.boxes, color: Colors.white, size: 50),
                                                  ),
                                                ),
                                              ),
                                            )
                                          else
                                            Container(
                                              width: 105,
                                              height: 105,
                                              decoration: const BoxDecoration(
                                                gradient: AppColors.primaryGradient,
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(LucideIcons.boxes, color: Colors.white, size: 50),
                                            ),
                                          const SizedBox(height: 8),
                                          // Company Name Vertically Stacked Center
                                          Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 10.0),
                                            child: Text(
                                              companySettings.companyName.isNotEmpty ? companySettings.companyName : "ApexDesk",
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w900,
                                                fontSize: 17,
                                                color: isDark ? Colors.white : AppColors.textPrimaryLight,
                                                letterSpacing: -0.3,
                                                height: 1.15,
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                        ),

                        Divider(
                          height: 1,
                          thickness: 1,
                          indent: 12,
                          endIndent: 12,
                          color: isDark
                              ? Colors.white12
                              : Colors.black.withValues(alpha: 0.06),
                        ),
                        const SizedBox(height: 12),

                        // Navigation items
                        Expanded(
                          child: (() {
                            final currentRoute = GoRouterState.of(
                              context,
                            ).uri.toString();
                            final activeIndex = _menuItems.indexWhere((item) {
                              return currentRoute == item['route'] ||
                                  (item['route'] == '/employee' &&
                                      (currentRoute == '/employee' ||
                                          currentRoute ==
                                              '/employee/dashboard'));
                            });

                            final paddingV =
                                uiPrefs.density == LayoutDensity.compact
                                ? 5.0
                                : (uiPrefs.density == LayoutDensity.spacious
                                      ? 11.0
                                      : 7.0);
                            final marginB =
                                uiPrefs.density == LayoutDensity.compact
                                ? 1.0
                                : (uiPrefs.density == LayoutDensity.spacious
                                      ? 3.0
                                      : 2.0);
                            final itemContentHeight = 18.0 + (paddingV * 2);
                            final totalItemHeight = itemContentHeight + marginB;

                            return SingleChildScrollView(
                              padding: EdgeInsets.symmetric(
                                horizontal: isSidebarExpanded ? 10 : 4,
                              ),
                              child: Stack(
                                children: [
                                  if (activeIndex >= 0)
                                    AnimatedPositioned(
                                      duration: _animDuration(
                                        uiPrefs.animStyle,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      top: activeIndex * totalItemHeight,
                                      left: 0,
                                      right: 0,
                                      height: itemContentHeight,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          gradient: AppColors.primaryGradient,
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: AppColors.primary
                                                  .withValues(alpha: 0.30),
                                              blurRadius: 10,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  Column(
                                    children: List.generate(_menuItems.length, (
                                      index,
                                    ) {
                                      final item = _menuItems[index];
                                      final isSelected = index == activeIndex;

                                      return _EmployeeSidebarItem(
                                        item: item,
                                        isSelected: isSelected,
                                        isSidebarExpanded: isSidebarExpanded,
                                        isDark: isDark,
                                        paddingV: paddingV,
                                        marginB: marginB,
                                        onTap: () =>
                                            context.go(item['route'] as String),
                                      );
                                    }),
                                  ),
                                ],
                              ),
                            );
                          })(),
                        ),

                        // Logout Button Footer
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: HoverScaleWrapper(
                            scaleOffset: 0.03,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () async {
                                final confirm = await showWorkspaceDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text("Logout"),
                                    content: const Text(
                                      "Are you sure you want to logout?",
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(false),
                                        child: const Text("Cancel"),
                                      ),
                                      FilledButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(true),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: AppColors.error,
                                        ),
                                        child: const Text("Logout"),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  if (context.mounted) {
                                    context.go('/login');
                                  }
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                  horizontal: 16,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.primary.withValues(
                                        alpha: 0.4,
                                      ),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      LucideIcons.logOut,
                                      size: 16,
                                      color: Colors.white,
                                    ),
                                    if (isSidebarExpanded) ...[
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: const Text(
                                          'Logout',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          overflow: TextOverflow.fade,
                                          maxLines: 1,
                                          softWrap: false,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // ─── MAIN AREA (Top Bar + Content Push Together) ──────
              Expanded(
                child: AnimatedBuilder(
                  animation: _notifPanelAnim,
                  builder: (context, child) {
                    final rightPadding = 250.0 * _notifPanelAnim.value;
                    return Padding(
                      padding: EdgeInsets.only(right: rightPadding),
                      child: child,
                    );
                  },
                  child: Column(
                    children: [
                      // ─── IMPERSONATION BANNER ──────────────────────
                      if (impersonation.isImpersonating)
                        _buildImpersonationBanner(context, impersonation),

                      // ─── TOP BAR ──────────────────────────────────
                      _buildTopBar(
                        context,
                        isDark,
                        isDesktop,
                        initials,
                        dynamicName,
                        profile,
                        notifications,
                        uiPrefs,
                      ),

                      // ─── CONTENT ───
                      Expanded(
                        child: AnimatedContainer(
                          duration: _animDuration(uiPrefs.animStyle),
                          margin: isDesktop
                              ? const EdgeInsets.only(bottom: 12, right: 12)
                              : EdgeInsets.zero,
                          decoration: isDesktop
                              ? BoxDecoration(
                                  color: isDark
                                      ? AppColors.surfaceDark
                                      : AppColors.backgroundLight,
                                  borderRadius: const BorderRadius.only(
                                    bottomLeft: Radius.circular(20),
                                    bottomRight: Radius.circular(20),
                                  ),
                                )
                              : null,
                          child: ClipRRect(
                            borderRadius: isDesktop
                                ? const BorderRadius.only(
                                    bottomLeft: Radius.circular(20),
                                    bottomRight: Radius.circular(20),
                                  )
                                : BorderRadius.zero,
                            child: widget.child,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // ─── NOTIFICATION SIDEBAR (Push Layout, 250px Floating Panel) ──────
          AnimatedBuilder(
            animation: _notifPanelAnim,
            builder: (context, child) {
              final dx = (1 - _notifPanelAnim.value) * 250.0;
              return Positioned(
                right: -dx,
                top: 0,
                bottom: 0,
                width: 250.0,
                child: FadeTransition(opacity: _notifPanelAnim, child: child!),
              );
            },
            child: NotificationDrawer(
              onClose: _toggleNotificationPanel,
              isEmployee: true,
            ),
          ),

          // ─── SETTINGS PANEL OVERLAY ───────────────────────────────
          if (_settingsPanelOpen)
            GestureDetector(
              onTap: _toggleSettingsPanel,
              child: Container(color: Colors.black.withValues(alpha: 0.3)),
            ),
          // ─── SETTINGS PANEL ────────────────────────────────────────
          AnimatedBuilder(
            animation: _settingsPanelAnim,
            builder: (context, child) {
              final dx = (1 - _settingsPanelAnim.value) * 340;
              return Positioned(
                right: -dx,
                top: 0,
                bottom: 0,
                width: 340,
                child: child!,
              );
            },
            child: _buildSettingsPanel(context, isDark, uiPrefs),
          ),
        ],
      ),
    );
  }

  // ─── IMPERSONATION BANNER ──────────────────────────────────────────────────
  Widget _buildImpersonationBanner(BuildContext context, ImpersonationState impersonation) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      margin: const EdgeInsets.only(top: 12, right: 12, bottom: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7), // Light amber
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF59E0B)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(LucideIcons.shieldAlert, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  "ADMINISTRATOR IMPERSONATION MODE",
                  style: TextStyle(
                    color: Color(0xFFB45309),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
                RichText(
                  text: TextSpan(
                    style: const TextStyle(color: Color(0xFF78350F), fontSize: 13),
                    children: [
                      const TextSpan(text: "You are currently viewing this portal as "),
                      TextSpan(
                        text: "${impersonation.impersonatedEmployeeName ?? 'Employee'} (${impersonation.impersonatedEmployeeId ?? ''})",
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const TextSpan(text: ". Admin privileges are restricted in this mode."),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ElevatedButton.icon(
            onPressed: () => ref.read(impersonationProvider.notifier).exitImpersonation(context),
            icon: const Icon(LucideIcons.logOut, size: 15),
            label: const Text("Exit Employee View", style: TextStyle(fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              elevation: 2,
            ),
          ),
        ],
      ),
    );
  }

  // ─── TOP BAR ──────────────────────────────────────────────────────────────
  Widget _buildTopBar(
    BuildContext context,
    bool isDark,
    bool isDesktop,
    String initials,
    String displayName,
    ProfileData profile,
    List<AppNotification> notifications,
    EmployeeUiPrefs uiPrefs,
  ) {
    return Container(
      margin: isDesktop
          ? const EdgeInsets.only(top: 12, right: 12)
          : EdgeInsets.zero,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: isDesktop
            ? const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              )
            : BorderRadius.zero,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          if (isDesktop) ...[
            StreamBuilder<DateTime>(
              stream: Stream.periodic(
                const Duration(seconds: 1),
                (_) => DateTime.now(),
              ),
              builder: (context, snapshot) {
                final now = snapshot.data ?? DateTime.now();
                final greeting = now.hour < 12
                    ? 'Good Morning'
                    : now.hour < 17
                    ? 'Good Afternoon'
                    : 'Good Evening';
                final dateStr = DateFormat(
                  'EEEE, dd MMMM yyyy • hh:mm a',
                ).format(now);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$greeting, ${displayName.isNotEmpty ? displayName.split(" ").first : "Employee"} 👋',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: isDark
                            ? Colors.white
                            : AppColors.textPrimaryLight,
                      ),
                    ),
                    Text(
                      dateStr,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(width: 20),
          ],
          const Spacer(),
          const SizedBox(width: 12),
          _topBarIconBtn(
            isDark ? LucideIcons.sun : LucideIcons.moon,
            isDark ? Colors.amber : AppColors.primary,
            isDark,
            () {
              final cur = ref.read(themeModeProvider);
              ref
                  .read(themeModeProvider.notifier)
                  .setThemeMode(
                    cur == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark,
                  );
            },
            tooltip: isDark ? 'Light Mode' : 'Dark Mode',
          ),
          const SizedBox(width: 8),
          Builder(
            builder: (context) {
              final unreadNotifCount = notifications
                  .where((n) => !n.isRead)
                  .length;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  _topBarIconBtn(
                    LucideIcons.bell,
                    isDark ? Colors.white70 : AppColors.textPrimaryLight,
                    isDark,
                    _toggleNotificationPanel,
                    tooltip: 'Notifications',
                  ),
                  if (unreadNotifCount > 0)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(
                                0xFFEF4444,
                              ).withValues(alpha: 0.5),
                              blurRadius: 6,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        child: Center(
                          child: Text(
                            unreadNotifCount > 99 ? '99+' : '$unreadNotifCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              height: 1.0,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),

          const SizedBox(width: 8),

          // Settings panel toggle
          HoverScaleWrapper(
            scaleOffset: 0.1,
            child: GestureDetector(
              onTap: _toggleSettingsPanel,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _settingsPanelOpen
                      ? AppColors.primary
                      : (isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.grey.withValues(alpha: 0.08)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  LucideIcons.settings2,
                  size: 16,
                  color: _settingsPanelOpen
                      ? Colors.white
                      : (isDark ? Colors.white70 : AppColors.textPrimaryLight),
                ),
              ),
            ),
          ),

          const SizedBox(width: 12),

          // Avatar + Profile Button
          InkWell(
            onTap: () => context.push('/employee/profile'),
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 4.0,
                vertical: 2.0,
              ),
              child: Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.4),
                        width: 2,
                      ),
                    ),
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: AppColors.primary,
                      backgroundImage: profile.imageBytes != null
                          ? MemoryImage(profile.imageBytes!)
                          : profile.imagePath != null
                          ? FileImage(File(profile.imagePath!)) as ImageProvider
                          : null,
                      child:
                          profile.imageBytes == null &&
                              profile.imagePath == null
                          ? Text(
                              initials,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            )
                          : null,
                    ),
                  ),
                  if (isDesktop) ...[
                    const SizedBox(width: 10),
                    Text(
                      "Profile",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: isDark
                            ? Colors.white
                            : AppColors.textPrimaryLight,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── SETTINGS PANEL ────────────────────────────────────────────────────────
  Widget _buildSettingsPanel(
    BuildContext context,
    bool isDark,
    EmployeeUiPrefs uiPrefs,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 24,
            offset: const Offset(-4, 0),
          ),
        ],
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 16, 16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      LucideIcons.settings2,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Customize Panel',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: isDark ? Colors.white : AppColors.textPrimaryLight,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: Icon(
                      LucideIcons.x,
                      size: 18,
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                    onPressed: _toggleSettingsPanel,
                  ),
                ],
              ),
            ),

            Divider(
              height: 1,
              color: isDark
                  ? Colors.white12
                  : Colors.black.withValues(alpha: 0.06),
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // THEME SECTION
                    _settingsSection(
                      context,
                      isDark,
                      icon: LucideIcons.palette,
                      title: 'Theme',
                      child: Column(
                        children: [
                          _themeBtn(
                            context,
                            isDark,
                            'Light Mode',
                            LucideIcons.sun,
                            ThemeMode.light,
                          ),
                          const SizedBox(height: 8),
                          _themeBtn(
                            context,
                            isDark,
                            'Dark Mode',
                            LucideIcons.moon,
                            ThemeMode.dark,
                          ),
                          const SizedBox(height: 8),
                          _themeBtn(
                            context,
                            isDark,
                            'System Default',
                            LucideIcons.monitor,
                            ThemeMode.system,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // LAYOUT DENSITY
                    _settingsSection(
                      context,
                      isDark,
                      icon: LucideIcons.layoutGrid,
                      title: 'Layout Density',
                      child: Column(
                        children: [
                          _densityBtn(
                            context,
                            isDark,
                            'Compact',
                            LucideIcons.minimize2,
                            LayoutDensity.compact,
                            uiPrefs,
                          ),
                          const SizedBox(height: 8),
                          _densityBtn(
                            context,
                            isDark,
                            'Comfortable',
                            LucideIcons.expand,
                            LayoutDensity.comfortable,
                            uiPrefs,
                          ),
                          const SizedBox(height: 8),
                          _densityBtn(
                            context,
                            isDark,
                            'Spacious',
                            LucideIcons.maximize2,
                            LayoutDensity.spacious,
                            uiPrefs,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // ANIMATION STYLE
                    _settingsSection(
                      context,
                      isDark,
                      icon: LucideIcons.zap,
                      title: 'Animation Style',
                      child: Column(
                        children: [
                          _animBtn(
                            context,
                            isDark,
                            'Smooth',
                            LucideIcons.waves,
                            EmsAnimStyle.smooth,
                            uiPrefs,
                          ),
                          const SizedBox(height: 8),
                          _animBtn(
                            context,
                            isDark,
                            'Snappy',
                            LucideIcons.zap,
                            EmsAnimStyle.snappy,
                            uiPrefs,
                          ),
                          const SizedBox(height: 8),
                          _animBtn(
                            context,
                            isDark,
                            'No Animation',
                            LucideIcons.minus,
                            EmsAnimStyle.none,
                            uiPrefs,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // SIDEBAR
                    _settingsSection(
                      context,
                      isDark,
                      icon: LucideIcons.sidebar,
                      title: 'Sidebar',
                      child: Column(
                        children: [
                          _settingsToggle(
                            context,
                            isDark,
                            label: 'Collapse Sidebar',
                            subtitle: 'Show icons only',
                            value: uiPrefs.collapsedSidebar,
                            onChanged: (_) => ref
                                .read(employeeUiProvider.notifier)
                                .toggleCollapsedSidebar(),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // QUICK ACTIONS
                    _settingsSection(
                      context,
                      isDark,
                      icon: LucideIcons.bolt,
                      title: 'Quick Actions',
                      child: Column(
                        children: [
                          _quickActionBtn(
                            context,
                            isDark,
                            icon: LucideIcons.calendarPlus,
                            label: 'Apply Leave',
                            color: AppColors.warning,
                            onTap: () {
                              _toggleSettingsPanel();
                              context.go('/employee/leave');
                            },
                          ),

                          _quickActionBtn(
                            context,
                            isDark,
                            icon: LucideIcons.download,
                            label: 'Download Payslip',
                            color: AppColors.success,
                            onTap: () {
                              _toggleSettingsPanel();
                              context.go('/employee/salary');
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Footer
            Padding(
              padding: const EdgeInsets.all(16),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.info, color: Colors.white, size: 16),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Settings are saved automatically.',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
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
    );
  }

  Widget _settingsSection(
    BuildContext context,
    bool isDark, {
    required IconData icon,
    required String title,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 14, color: AppColors.primary),
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: isDark ? Colors.white : AppColors.textPrimaryLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    );
  }

  Widget _themeBtn(
    BuildContext context,
    bool isDark,
    String label,
    IconData icon,
    ThemeMode mode,
  ) {
    final current = ref.watch(themeModeProvider);
    final isSelected = current == mode;
    return GestureDetector(
      onTap: () => ref.read(themeModeProvider.notifier).setThemeMode(mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: 0.1)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.grey.withValues(alpha: 0.05)),
          border: Border.all(
            color: isSelected
                ? AppColors.primary
                : (isDark
                      ? Colors.white12
                      : Colors.grey.withValues(alpha: 0.2)),
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected
                  ? AppColors.primary
                  : (isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  color: isSelected
                      ? AppColors.primary
                      : (isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight),
                ),
              ),
            ),
            if (isSelected)
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _densityBtn(
    BuildContext context,
    bool isDark,
    String label,
    IconData icon,
    LayoutDensity density,
    EmployeeUiPrefs prefs,
  ) {
    final isSelected = prefs.density == density;
    return GestureDetector(
      onTap: () => ref.read(employeeUiProvider.notifier).setDensity(density),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.secondary.withValues(alpha: 0.1)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.grey.withValues(alpha: 0.05)),
          border: Border.all(
            color: isSelected
                ? AppColors.secondary
                : (isDark
                      ? Colors.white12
                      : Colors.grey.withValues(alpha: 0.2)),
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected
                  ? AppColors.secondary
                  : (isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  color: isSelected
                      ? AppColors.secondary
                      : (isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight),
                ),
              ),
            ),
            if (isSelected)
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: AppColors.secondary,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _animBtn(
    BuildContext context,
    bool isDark,
    String label,
    IconData icon,
    EmsAnimStyle style,
    EmployeeUiPrefs prefs,
  ) {
    final isSelected = prefs.animStyle == style;
    return GestureDetector(
      onTap: () => ref.read(employeeUiProvider.notifier).setAnimStyle(style),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.accent.withValues(alpha: 0.1)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.grey.withValues(alpha: 0.05)),
          border: Border.all(
            color: isSelected
                ? AppColors.accent
                : (isDark
                      ? Colors.white12
                      : Colors.grey.withValues(alpha: 0.2)),
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected
                  ? AppColors.accent
                  : (isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  color: isSelected
                      ? AppColors.accent
                      : (isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight),
                ),
              ),
            ),
            if (isSelected)
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _settingsToggle(
    BuildContext context,
    bool isDark, {
    required String label,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                ),
              ),
            ],
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeThumbColor: AppColors.primary,
        ),
      ],
    );
  }

  Widget _quickActionBtn(
    BuildContext context,
    bool isDark, {
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          border: Border.all(color: color.withValues(alpha: 0.2)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ),
            Icon(LucideIcons.chevronRight, size: 14, color: color),
          ],
        ),
      ),
    );
  }

  Widget _topBarIconBtn(
    IconData icon,
    Color color,
    bool isDark,
    VoidCallback onTap, {
    String? tooltip,
  }) {
    return HoverScaleWrapper(
      scaleOffset: 0.1,
      child: Tooltip(
        message: tooltip ?? '',
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.grey.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
        ),
      ),
    );
  }
}

class _EmployeeSidebarItem extends StatefulWidget {
  final Map<String, dynamic> item;
  final bool isSelected;
  final bool isSidebarExpanded;
  final bool isDark;
  final double paddingV;
  final double marginB;
  final VoidCallback onTap;

  const _EmployeeSidebarItem({
    required this.item,
    required this.isSelected,
    required this.isSidebarExpanded,
    required this.isDark,
    required this.paddingV,
    required this.marginB,
    required this.onTap,
  });

  @override
  State<_EmployeeSidebarItem> createState() => _EmployeeSidebarItemState();
}

class _EmployeeSidebarItemState extends State<_EmployeeSidebarItem> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final title = widget.item['title'] as String;
    final icon = widget.item['icon'] as IconData;
    final badge = widget.item['badge'] as String?;

    final iconColor = widget.isSelected
        ? Colors.white
        : (widget.isDark
              ? AppColors.textSecondaryDark
              : AppColors.textSecondaryLight);

    final textColor = widget.isSelected
        ? Colors.white
        : (widget.isDark
              ? AppColors.textSecondaryDark
              : AppColors.textSecondaryLight);

    return Tooltip(
      message: !widget.isSidebarExpanded ? title : '',
      preferBelow: false,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: Listener(
          onPointerDown: (_) {
            if (mounted) setState(() => _isPressed = true);
          },
          onPointerUp: (_) {
            if (mounted) setState(() => _isPressed = false);
          },
          onPointerCancel: (_) {
            if (mounted) setState(() => _isPressed = false);
          },
          child: AnimatedScale(
            scale: _isPressed ? 0.98 : 1.00,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              margin: EdgeInsets.only(bottom: widget.marginB),
              decoration: BoxDecoration(
                color: _isHovered && !widget.isSelected
                    ? (widget.isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.black.withValues(alpha: 0.05))
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.hardEdge,
                child: InkWell(
                  onTap: widget.onTap,
                  hoverColor: Colors.transparent,
                  focusColor: Colors.transparent,
                  splashColor: AppColors.primary.withValues(alpha: 0.15),
                  highlightColor: AppColors.primary.withValues(alpha: 0.05),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: widget.isSidebarExpanded ? 12 : 6,
                      vertical: widget.paddingV,
                    ),
                    child: Row(
                      mainAxisAlignment: widget.isSidebarExpanded
                          ? MainAxisAlignment.start
                          : MainAxisAlignment.center,
                      children: [
                        AnimatedScale(
                          scale: _isHovered ? 1.05 : 1.00,
                          duration: const Duration(milliseconds: 160),
                          curve: Curves.easeOutCubic,
                          child: Icon(icon, size: 18, color: iconColor),
                        ),
                        if (widget.isSidebarExpanded) ...[
                          const SizedBox(width: 12),
                          Expanded(
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 160),
                              curve: Curves.easeOutCubic,
                              style: TextStyle(
                                color: textColor,
                                fontWeight: FontWeight.w500,
                                fontSize: 13,
                              ),
                              child: Text(
                                title,
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ),
                          ),
                          if (badge != null)
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: widget.isSelected
                                      ? Colors.white.withValues(alpha: 0.3)
                                      : AppColors.error,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  badge,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                        ] else if (badge != null) ...[
                          const SizedBox(width: 4),
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.error,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
