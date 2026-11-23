import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_colors.dart';
import '../animations/hover_scale_wrapper.dart';
import '../providers/profile_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/employee_ui_provider.dart';
import '../providers/impersonation_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/notes_provider.dart';
import '../providers/workspace_chat_unread_provider.dart';
import '../models/personal_note_model.dart';
import '../services/api_config.dart';
import 'notifications/notification_drawer.dart';
import 'notifications/incoming_chat_toast.dart';
import 'notes/alarm_alert_dialog.dart';
import 'notes/floating_sticky_note_widget.dart';
import 'dashboard_shell.dart' show heroSearchFocusTriggerProvider;
import 'package:project_office/utils/workspace_utils.dart';
import 'sidebar/sidebar_container.dart';
import 'app_glass_container.dart';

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
  StreamSubscription<PersonalNoteModel>? _alarmSub;
  StreamSubscription? _chatSub;

  List<Map<String, dynamic>> get _menuItems => [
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
          'title': 'Rock',
          'icon': LucideIcons.listTodo,
          'route': '/employee/tasks',
          'badge': null,
        },
        {
          'title': 'Messages',
          'icon': LucideIcons.messagesSquare,
          'route': '/employee/messages',
          'badge': null,
        },
        {
          'title': 'Notes & Alarms',
          'icon': LucideIcons.notebookPen,
          'route': '/employee/notes',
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
        {
          'title': 'Notifications',
          'icon': LucideIcons.bell,
          'route': '/employee/notifications',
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

    // Listen for real-time due alarms to pop up alert modal
    _alarmSub = ref.read(notesProvider.notifier).dueAlarmStream.listen((dueNote) {
      if (mounted) {
        AlarmAlertDialog.show(context, dueNote);
      }
    });

    // Listen for incoming messages to show live toast notification
    _chatSub = ref.read(workspaceChatUnreadProvider.notifier).newChatStream.listen((data) {
      if (!mounted) return;
      final sender = (data['sender_name'] ?? 'Colleague').toString();
      final projName = (data['project_name'] ?? 'Chat').toString();
      final text = (data['message'] ?? '').toString();
      final pid = (data['project_id'] as num?)?.toInt() ?? 0;

      IncomingChatMessageToast.show(
        context,
        senderName: sender,
        message: text,
        channelOrDmName: projName,
        projectId: pid,
        isAdmin: false,
      );

      ref.read(notificationProvider.notifier).loadLiveNotifications(force: true);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Use silent:true so this startup fetch does NOT transition the provider
      // to AsyncValue.loading() and does NOT overwrite a mock employee user
      // that may have been set by startImpersonation() just before the shell
      // was mounted.  The 3-second auto-sync timer will keep the user in sync.
      ref.read(currentUserProvider.notifier).fetchCurrentUser(silent: true);
    });
  }

  @override
  void dispose() {
    _alarmSub?.cancel();
    _chatSub?.cancel();
    HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    _settingsPanelCtrl.dispose();
    _notifPanelCtrl.dispose();
    super.dispose();
  }

  bool _handleGlobalKey(KeyEvent event) {
    if (event is KeyDownEvent) {
      final isControlOrCmd = HardwareKeyboard.instance.isControlPressed ||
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
    final nameWords =
        cleanName.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final initials = nameWords.isEmpty
        ? 'E'
        : (nameWords.length == 1
            ? nameWords[0][0].toUpperCase()
            : (nameWords[0][0] + nameWords[1][0]).toUpperCase());

    final isSidebarExpanded = !uiPrefs.collapsedSidebar;

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF090D16) : const Color(0xFFF1F5FB),
      body: Stack(
        children: [
          // Net Theme Ambient Glow Backdrop (Cyan/Indigo/Rose auras for true glassmorphism)
          Positioned(
            top: -100,
            right: 120,
            child: IgnorePointer(
              child: Container(
                width: 650,
                height: 480,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      (isDark
                              ? const Color(0xFF6366F1)
                              : const Color(0xFF818CF8))
                          .withValues(alpha: isDark ? 0.18 : 0.16),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 250,
            left: 280,
            child: IgnorePointer(
              child: Container(
                width: 500,
                height: 400,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      (isDark
                              ? const Color(0xFFEC4899)
                              : const Color(0xFFF472B6))
                          .withValues(alpha: isDark ? 0.08 : 0.07),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -120,
            left: 180,
            child: IgnorePointer(
              child: Container(
                width: 650,
                height: 500,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      (isDark
                              ? const Color(0xFF06B6D4)
                              : const Color(0xFF38BDF8))
                          .withValues(alpha: isDark ? 0.14 : 0.13),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),

          Row(
            children: [
              // ─── SIDEBAR ──────────────────────────────────────────
              if (isDesktop)
                (() {
                  final currentRoute = GoRouterState.of(context).uri.toString();
                  final activeIndex = _menuItems.indexWhere((item) {
                    final route = item['route'] as String;
                    if (route == '/employee') {
                      return currentRoute == '/employee' ||
                          currentRoute == '/employee/' ||
                          currentRoute == '/employee/dashboard';
                    }
                    return currentRoute == route ||
                        currentRoute.startsWith('$route/') ||
                        currentRoute.startsWith('$route?');
                  });

                  final unreadNotifCount =
                      notifications.where((n) => !n.isRead).length;
                  final unreadChatCount =
                      ref.watch(workspaceChatUnreadProvider).totalUnread;

                  final items = _menuItems.map((item) {
                    final isNotif = item['route'] == '/employee/notifications';
                    final isMessages = item['route'] == '/employee/messages';
                    return SidebarNavigationItem(
                      title: item['title'] as String,
                      icon: item['icon'] as IconData,
                      route: item['route'] as String,
                      badgeCount: isNotif
                          ? (unreadNotifCount > 0 ? unreadNotifCount : null)
                          : (isMessages
                              ? (unreadChatCount > 0 ? unreadChatCount : null)
                              : (item['badge'] as int?)),
                    );
                  }).toList();

                  return SidebarContainer(
                    isCollapsed: !isSidebarExpanded,
                    isDark: isDark,
                    isDashboardPage: currentRoute == '/employee' ||
                        currentRoute == '/employee/',
                    companyName: companySettings.companyName.isEmpty
                        ? 'Employee Portal'
                        : companySettings.companyName,
                    companyTagline: companySettings.companyTagline.isNotEmpty
                        ? companySettings.companyTagline
                        : 'Employee Workspace',
                    logoUrl: companySettings.companyLogoUrl,
                    onToggle: () => ref
                        .read(employeeUiProvider.notifier)
                        .toggleCollapsedSidebar(),
                    items: items,
                    activeIndex: activeIndex,
                    onLogoutTap: () async {
                      final confirm = await showWorkspaceDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text("Logout"),
                          content:
                              const Text("Are you sure you want to logout?"),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
                              child: const Text("Cancel"),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.of(ctx).pop(true),
                              style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.error),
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
                  );
                })(),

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
                        impersonation,
                      ),

                      // ─── CONTENT ───
                      Expanded(
                        child: AnimatedContainer(
                          duration: _animDuration(uiPrefs.animStyle),
                          margin: isDesktop
                              ? const EdgeInsets.only(bottom: 12, right: 12, left: 12)
                              : EdgeInsets.zero,
                          decoration: isDesktop
                              ? BoxDecoration(
                                  color: Colors.transparent,
                                  borderRadius: BorderRadius.circular(22),
                                )
                              : null,
                          child: ClipRRect(
                            borderRadius: isDesktop
                                ? BorderRadius.circular(22)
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

          // ─── FLOATING STICKY NOTE WIDGET ────────────────────────────
          const Positioned(
            right: 24,
            bottom: 24,
            child: FloatingStickyNoteWidget(isAdmin: false),
          ),
        ],
      ),
    );
  }

  // ─── COMPACT IMPERSONATION CAPSULE ──────────────────────────────────────────
  Widget _buildCompactImpersonationCapsule(
    BuildContext context,
    ImpersonationState impersonation,
    bool isDark,
  ) {
    final employeeName = impersonation.impersonatedEmployeeName ?? 'Employee';
    final employeeId = impersonation.impersonatedEmployeeId;
    final idText =
        (employeeId != null && employeeId.isNotEmpty) ? ' ($employeeId)' : '';

    return Tooltip(
      message: 'Admin privileges are restricted in this mode.',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : const Color(0xFFE2E8F0),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Subtle Amber Dot Indicator
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: Color(0xFFF59E0B),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            // Text
            Flexible(
              child: Text(
                'Viewing as: $employeeName$idText',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? const Color(0xFFE2E8F0)
                      : const Color(0xFF334155),
                  letterSpacing: -0.1,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
            const SizedBox(width: 10),
            // Minimal Ghost Exit Button
            InkWell(
              onTap: () => ref
                  .read(impersonationProvider.notifier)
                  .exitImpersonation(context),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : const Color(0xFFE2E8F0).withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.15)
                        : const Color(0xFFCBD5E1),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Exit',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color:
                            isDark ? Colors.white70 : const Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(width: 3),
                    Icon(
                      LucideIcons.x,
                      size: 11,
                      color: isDark ? Colors.white70 : const Color(0xFF475569),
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
    ImpersonationState impersonation,
  ) {
    final currentUser = ref.watch(currentUserProvider).asData?.value;
    return AppGlassContainer(
      isGlass: true,
      margin: EdgeInsets.fromLTRB(
        isDesktop ? 16 : 8,
        isDesktop ? 12 : 6,
        isDesktop ? 16 : 8,
        6,
      ),
      borderRadius: BorderRadius.circular(20),
      hasShadow: true,
      child: Container(
        height: isDesktop ? 62 : 54,
        padding: EdgeInsets.symmetric(horizontal: isDesktop ? 20 : 12),
        child: Row(
          children: [
            if (isDesktop) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDark
                        ? [
                            const Color(0xFF6366F1).withValues(alpha: 0.18),
                            const Color(0xFF4F46E5).withValues(alpha: 0.08),
                          ]
                        : [
                            const Color(0xFFEEF2FF),
                            const Color(0xFFE0E7FF),
                          ],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        LucideIcons.user,
                        size: 13,
                        color: Color(0xFF6366F1),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      ref.watch(companySettingsProvider).companyShortName.isNotEmpty
                          ? '${ref.watch(companySettingsProvider).companyShortName} Portal'
                          : 'Employee Portal',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color:
                            isDark ? Colors.white : const Color(0xFF1E293B),
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
            ],
            const Spacer(),
            if (impersonation.isImpersonating) ...[
              _buildCompactImpersonationCapsule(
                context,
                impersonation,
                isDark,
              ),
              const SizedBox(width: 12),
            ],
            _topBarIconBtn(
              isDark ? LucideIcons.sun : LucideIcons.moon,
              isDark ? Colors.amber : const Color(0xFF6366F1),
              isDark,
              () {
                final cur = ref.read(themeModeProvider);
                ref.read(themeModeProvider.notifier).setThemeMode(
                      cur == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark,
                    );
              },
              tooltip: isDark ? 'Light Mode' : 'Dark Mode',
            ),
            const SizedBox(width: 8),
            Builder(
              builder: (context) {
                final unreadNotifCount =
                    notifications.where((n) => !n.isRead).length;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _topBarIconBtn(
                      LucideIcons.bell,
                      isDark ? Colors.white70 : const Color(0xFF334155),
                      isDark,
                      _toggleNotificationPanel,
                      tooltip: 'Notifications',
                    ),
                    if (unreadNotifCount > 0)
                      Positioned(
                        top: 2,
                        right: 2,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF0F172A)
                                  : Colors.white,
                              width: 1.2,
                            ),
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
              scaleOffset: 0.05,
              child: GestureDetector(
                onTap: _toggleSettingsPanel,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: _settingsPanelOpen
                        ? const Color(0xFF6366F1)
                        : (isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.04)),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : Colors.black.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Icon(
                    LucideIcons.settings2,
                    size: 17,
                    color: _settingsPanelOpen
                        ? Colors.white
                        : (isDark ? Colors.white70 : const Color(0xFF334155)),
                  ),
                ),
              ),
            ),

            const SizedBox(width: 12),

            // Avatar + Profile Button
            InkWell(
              onTap: () => context.push('/employee/profile'),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8.0,
                  vertical: 4.0,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : Colors.black.withValues(alpha: 0.08),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.5),
                          width: 1.5,
                        ),
                      ),
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: const Color(0xFF6366F1),
                        backgroundImage: currentUser?.profileImageUrl != null &&
                                currentUser!.profileImageUrl!.isNotEmpty
                            ? NetworkImage(
                                currentUser.profileImageUrl!.startsWith('http')
                                    ? currentUser.profileImageUrl!
                                    : '${ApiConfig.baseUrl}${currentUser.profileImageUrl!}',
                              )
                            : profile.imageBytes != null
                                ? MemoryImage(profile.imageBytes!)
                                : profile.imagePath != null
                                    ? FileImage(File(profile.imagePath!))
                                        as ImageProvider
                                    : null,
                        child: (currentUser?.profileImageUrl == null ||
                                    currentUser!.profileImageUrl!.isEmpty) &&
                                profile.imageBytes == null &&
                                profile.imagePath == null
                            ? Text(
                                initials,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              )
                            : null,
                      ),
                    ),
                    if (isDesktop) ...[
                      const SizedBox(width: 8),
                      Text(
                        displayName.isNotEmpty ? displayName : "Profile",
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color:
                              isDark ? Colors.white : const Color(0xFF1E293B),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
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
      scaleOffset: 0.05,
      child: Tooltip(
        message: tooltip ?? '',
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.12)
                    : Colors.black.withValues(alpha: 0.08),
              ),
            ),
            child: Icon(icon, size: 17, color: color),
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
        onEnter: (_) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _isHovered = true);
          });
        },
        onExit: (_) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _isHovered = false);
          });
        },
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
                  splashFactory: NoSplash.splashFactory,
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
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
