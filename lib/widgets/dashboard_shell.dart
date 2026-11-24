import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'sidebar/sidebar_container.dart';
import 'app_glass_container.dart';
import '../screens/admin/admin_dashboard.dart' show OpenSearchNotification;
import '../providers/auth_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/notes_provider.dart';
import '../providers/workspace_chat_unread_provider.dart';
import '../models/personal_note_model.dart';
import 'notifications/notification_drawer.dart';
import 'notifications/incoming_chat_toast.dart';
import 'notes/alarm_alert_dialog.dart';
import 'notes/floating_sticky_note_widget.dart';
import 'employee_security_dialog.dart';
import '../services/api_config.dart';

// Provider to trigger search focus when Ctrl+K is pressed anywhere
final heroSearchFocusTriggerProvider =
    NotifierProvider<HeroSearchFocusNotifier, int>(HeroSearchFocusNotifier.new);

class HeroSearchFocusNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void triggerFocus() {
    state++;
  }
}

class NavigationItem {
  final String title;
  final IconData icon;
  final String route;
  final String? group;
  final Color? iconColor;
  final String? imageAsset;

  NavigationItem({
    required this.title,
    required this.icon,
    required this.route,
    this.group,
    this.iconColor,
    this.imageAsset,
  });
}

class DashboardShell extends ConsumerStatefulWidget {
  final Widget child;
  final List<NavigationItem> navigationItems;
  final String userRole;

  const DashboardShell({
    super.key,
    required this.child,
    required this.navigationItems,
    required this.userRole,
  });

  @override
  ConsumerState<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends ConsumerState<DashboardShell>
    with TickerProviderStateMixin {
  bool _isSidebarCollapsed = false;
  bool _isNotificationDrawerOpen = false;

  late final AnimationController _notifDrawerCtrl;
  late final Animation<double> _notifDrawerFade;

  Timer? _clockTimer;
  StreamSubscription<PersonalNoteModel>? _alarmSub;
  StreamSubscription? _chatSub;
  DateTime _currentTime = DateTime.now();

  static const _kAccent = Color(0xFF6366F1);

  @override
  void initState() {
    super.initState();
    _loadSidebarState();
    HardwareKeyboard.instance.addHandler(_handleGlobalKey);

    _notifDrawerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _notifDrawerFade = CurvedAnimation(
      parent: _notifDrawerCtrl,
      curve: Curves.easeOutCubic,
    );

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _currentTime = DateTime.now();
        });
      }
    });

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
        isAdmin: true,
      );

      ref.read(notificationProvider.notifier).loadLiveNotifications(force: true);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(currentUserProvider.notifier).fetchCurrentUser();
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _alarmSub?.cancel();
    _chatSub?.cancel();
    HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    _notifDrawerCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSidebarState() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _isSidebarCollapsed = prefs.getBool('sidebar_collapsed') ?? false;
      });
    }
  }

  Future<void> _toggleSidebar() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _isSidebarCollapsed = !_isSidebarCollapsed;
    });
    await prefs.setBool('sidebar_collapsed', _isSidebarCollapsed);
  }

  void _openNotificationDrawer() {
    setState(() => _isNotificationDrawerOpen = true);
    _notifDrawerCtrl.forward();
  }

  void _closeNotificationDrawer() {
    _notifDrawerCtrl.reverse().then((_) {
      if (mounted) setState(() => _isNotificationDrawerOpen = false);
    });
  }

  // Key bindings: Ctrl+K (search), Ctrl+B (sidebar toggle), Shift+? (shortcuts cheat sheet)
  bool _handleGlobalKey(KeyEvent event) {
    if (event is KeyDownEvent) {
      final isControlOrCmd =
          HardwareKeyboard.instance.isControlPressed ||
          HardwareKeyboard.instance.isMetaPressed;

      // ESC closes notification drawer if open
      if (event.logicalKey == LogicalKeyboardKey.escape &&
          _isNotificationDrawerOpen) {
        _closeNotificationDrawer();
        return true;
      }

      if (isControlOrCmd && event.logicalKey == LogicalKeyboardKey.keyK) {
        ref.read(heroSearchFocusTriggerProvider.notifier).triggerFocus();
        OpenSearchNotification().dispatch(context);
        return true;
      }

      if (isControlOrCmd && event.logicalKey == LogicalKeyboardKey.keyB) {
        _toggleSidebar();
        return true;
      }

      if (isControlOrCmd && event.logicalKey == LogicalKeyboardKey.keyE) {
        final focus = FocusManager.instance.primaryFocus;
        if (focus?.context?.widget is! EditableText) {
          // Defer dialog open to avoid calling showDialog during the
          // HardwareKeyboard dispatch phase, which triggers a
          // !_debugDuringDeviceUpdate assertion in MouseTracker.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) EmployeeSecurityDialog.show(context);
          });
          return true;
        }
      }

      if (HardwareKeyboard.instance.isShiftPressed &&
          (event.logicalKey == LogicalKeyboardKey.slash ||
              event.character == '?')) {
        _showShortcutsModal(context);
        return true;
      }
    }
    return false;
  }

  void _showShortcutsModal(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                LucideIcons.keyboard,
                color: Color(0xFF6366F1),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              "Keyboard Shortcuts Cheat-Sheet",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _shortcutRow(
                "Ctrl + K  /  Cmd + K",
                "Open Global Search & Command Palette",
                isDark,
              ),
              const SizedBox(height: 10),
              _shortcutRow(
                "Ctrl + B  /  Cmd + B",
                "Toggle Left Sidebar Collapse",
                isDark,
              ),
              const SizedBox(height: 10),
              _shortcutRow(
                "Shift + ?",
                "Open Keyboard Shortcuts Cheat-Sheet",
                isDark,
              ),
              const SizedBox(height: 10),
              _shortcutRow(
                "Esc",
                "Close Modals & Notification Drawers",
                isDark,
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text("Got it!"),
          ),
        ],
      ),
    );
  }

  Widget _shortcutRow(String keyCombination, String description, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0F172A).withValues(alpha: 0.6)
            : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            description,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF6366F1).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: const Color(0xFF6366F1).withValues(alpha: 0.3),
              ),
            ),
            child: Text(
              keyCombination,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Color(0xFF6366F1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getInitials(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return 'A';
    final words = clean
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return 'A';
    if (words.length == 1) {
      return words[0][0].toUpperCase();
    }
    return (words[0][0] + words[1][0]).toUpperCase();
  }

  Widget _buildPageHeader(BuildContext context, bool isDark) {
    final currentUser = ref.watch(currentUserProvider).asData?.value;
    final userFirstName = (currentUser != null && currentUser.firstName.isNotEmpty)
        ? currentUser.firstName
        : (currentUser?.name.trim() ?? 'Admin');

    final hour = _currentTime.hour;
    String greeting = 'Good Evening';
    String icon = '🌙';
    if (hour < 12) {
      greeting = 'Good Morning';
      icon = '☀️';
    } else if (hour < 17) {
      greeting = 'Good Afternoon';
      icon = '☕';
    }
    
    final title = '$greeting, $userFirstName $icon';

    final isDesktopLayout = MediaQuery.of(context).size.width > 800;
    final formattedDate = isDesktopLayout
        ? DateFormat('EEEE, MMM d, yyyy • h:mm a').format(_currentTime)
        : DateFormat('MMM d • h:mm a').format(_currentTime);

    return SizedBox(
      key: ValueKey(title),
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: isDesktopLayout ? 17 : 14,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            formattedDate,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: isDesktopLayout ? 12.5 : 11,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white60 : const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isDesktop = size.width > 800;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentUser = ref.watch(currentUserProvider).asData?.value;
    final notifications = ref.watch(notificationProvider);
    final unreadNotifCount = notifications.where((n) => !n.isRead).length;

    final displayName = (currentUser != null && currentUser.firstName.isNotEmpty)
        ? currentUser.firstName
        : (widget.userRole.toLowerCase().contains('admin') ? 'Admin' : 'Employee');

    final initials = _getInitials(currentUser?.name ?? displayName);

    // Dynamic Company Branding from Provider
    final companySettings = ref.watch(companySettingsProvider);
    final companyName = companySettings.companyName.trim().isNotEmpty
        ? companySettings.companyName.trim()
        : "ApexDesk";
    final companyTagline = companySettings.companyTagline.trim().isNotEmpty
        ? companySettings.companyTagline.trim()
        : "Smart Office Solution";
    final logoUrl = companySettings.companyLogoUrl;

    return NotificationListener<OpenSearchNotification>(
      onNotification: (_) {
        return false;
      },
      child: Scaffold(
        backgroundColor: isDark
            ? const Color(0xFF090D16)
            : const Color(0xFFF1F5F9),
        body: Stack(
          children: [
            // Net Theme Ambient Glow Backdrop (Cyan/Indigo/Rose aura for true glassmorphism)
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
                // Left Navigation Sidebar
                if (isDesktop)
                  _buildSidebar(
                    context,
                    isDark,
                    companyName,
                    companyTagline,
                    logoUrl,
                  ),

                // Main Content (Top Bar + Content Push Together)
                Expanded(
                  child: AnimatedBuilder(
                    animation: _notifDrawerCtrl,
                    builder: (context, child) {
                      final rightPadding = 250.0 * _notifDrawerCtrl.value;
                      return Padding(
                        padding: EdgeInsets.only(right: rightPadding),
                        child: child,
                      );
                    },
                    child: Column(
                      children: [
                        // Floating Glassmorphic Command Ribbon
                        AppGlassContainer(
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
                            padding: EdgeInsets.symmetric(
                              horizontal: isDesktop ? 20 : 12,
                            ),
                            child: Row(
                              children: [
                                // ── Feature 1: Page Header (Title + Date) ──
                                Expanded(
                                  child: _buildPageHeader(context, isDark),
                                ),

                                const SizedBox(width: 16),

                                // ── Feature 2: 1-Click Quick Theme Switcher ──
                                InkWell(
                                  onTap: () {
                                    final currentThemeMode = ref.read(
                                      themeModeProvider,
                                    );
                                    final isCurrentlyDark =
                                        currentThemeMode == ThemeMode.dark ||
                                        (currentThemeMode == ThemeMode.system &&
                                            MediaQuery.of(
                                                  context,
                                                ).platformBrightness ==
                                                Brightness.dark);
                                    final newMode = isCurrentlyDark
                                        ? ThemeMode.light
                                        : ThemeMode.dark;
                                    ref
                                        .read(themeModeProvider.notifier)
                                        .setThemeMode(newMode);
                                  },
                                  borderRadius: BorderRadius.circular(14),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.10)
                                          : Colors.black.withValues(
                                              alpha: 0.05,
                                            ),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: isDark
                                            ? Colors.white.withValues(
                                                alpha: 0.15,
                                              )
                                            : Colors.black.withValues(
                                                alpha: 0.08,
                                              ),
                                        width: 1,
                                      ),
                                    ),
                                    child: Icon(
                                      isDark
                                          ? LucideIcons.sun
                                          : LucideIcons.moon,
                                      size: 19,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87,
                                    ),
                                  ),
                                ),

                                const SizedBox(width: 10),

                                // ── Feature 2b: Switch to Employee View (1-Tap for Mobile / Tablet / Desktop) ──
                                InkWell(
                                  onTap: () => EmployeeSecurityDialog.show(context),
                                  borderRadius: BorderRadius.circular(14),
                                  child: Tooltip(
                                    message: 'Switch to Employee View (Ctrl + E)',
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? Colors.white.withValues(alpha: 0.10)
                                            : Colors.black.withValues(
                                                alpha: 0.05,
                                              ),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: isDark
                                              ? Colors.white.withValues(
                                                  alpha: 0.15,
                                                )
                                              : Colors.black.withValues(
                                                  alpha: 0.08,
                                                ),
                                          width: 1,
                                        ),
                                      ),
                                      child: Icon(
                                        LucideIcons.userCheck,
                                        size: 19,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87,
                                      ),
                                    ),
                                  ),
                                ),

                                const SizedBox(width: 10),

                                // Notification Bell with spacious, reliable hit area
                                InkWell(
                                  onTap: () {
                                    if (_isNotificationDrawerOpen) {
                                      _closeNotificationDrawer();
                                    } else {
                                      _openNotificationDrawer();
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(14),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.10)
                                          : Colors.black.withValues(
                                              alpha: 0.05,
                                            ),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: isDark
                                            ? Colors.white.withValues(
                                                alpha: 0.15,
                                              )
                                            : Colors.black.withValues(
                                                alpha: 0.08,
                                              ),
                                        width: 1,
                                      ),
                                    ),
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Icon(
                                          LucideIcons.bell,
                                          size: 19,
                                          color: isDark
                                              ? Colors.white
                                              : Colors.black87,
                                        ),
                                        if (unreadNotifCount > 0)
                                          Positioned(
                                            top: -6,
                                            right: -6,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 5,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFEF4444),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                border: Border.all(
                                                  color: isDark
                                                      ? const Color(0xFF0F172A)
                                                      : Colors.white,
                                                  width: 1.5,
                                                ),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: const Color(
                                                      0xFFEF4444,
                                                    ).withValues(alpha: 0.4),
                                                    blurRadius: 6,
                                                  ),
                                                ],
                                              ),
                                              constraints: const BoxConstraints(
                                                minWidth: 16,
                                                minHeight: 16,
                                              ),
                                              child: Text(
                                                '$unreadNotifCount',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  height: 1.0,
                                                ),
                                                textAlign: TextAlign.center,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),

                                const SizedBox(width: 16),

                                // Profile Button (SaaS Pill Design)
                                InkWell(
                                  onTap: () => context.push('/admin/profile'),
                                  borderRadius: BorderRadius.circular(20),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8.0,
                                      vertical: 3.0,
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
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: [
                                        Container(
                                          width: 26,
                                          height: 26,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: _kAccent.withValues(alpha: 0.5),
                                              width: 1.2,
                                            ),
                                          ),
                                          child: ClipOval(
                                            child: (currentUser?.profileImageUrl != null &&
                                                    currentUser!.profileImageUrl!.isNotEmpty)
                                                ? Image.network(
                                                    currentUser.profileImageUrl!.startsWith('http')
                                                        ? currentUser.profileImageUrl!
                                                        : '${ApiConfig.baseUrl}${currentUser.profileImageUrl!}',
                                                    width: 26,
                                                    height: 26,
                                                    fit: BoxFit.cover,
                                                    errorBuilder: (context, error, stackTrace) => Container(
                                                      color: _kAccent,
                                                      alignment: Alignment.center,
                                                      child: Text(
                                                        initials,
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontWeight: FontWeight.bold,
                                                          fontSize: 10,
                                                        ),
                                                      ),
                                                    ),
                                                  )
                                                : Container(
                                                    color: _kAccent,
                                                    alignment: Alignment.center,
                                                    child: Text(
                                                      initials,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontWeight: FontWeight.bold,
                                                        fontSize: 10,
                                                      ),
                                                    ),
                                                  ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              displayName,
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 11.5,
                                                color: isDark
                                                    ? Colors.white
                                                    : const Color(0xFF0F172A),
                                                height: 1.0,
                                              ),
                                            ),
                                            const SizedBox(height: 1),
                                            Text(
                                              widget.userRole.toLowerCase().contains('admin')
                                                  ? 'Super Administrator'
                                                  : 'Staff Member',
                                              style: const TextStyle(
                                                fontSize: 9,
                                                color: _kAccent,
                                                fontWeight: FontWeight.w600,
                                                height: 1.0,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(width: 4),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Main Page Child Body
                        Expanded(child: widget.child),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // ─── NOTIFICATION SIDEBAR (Push Layout, 250px Edge-Attached Panel) ──────
            AnimatedBuilder(
              animation: _notifDrawerCtrl,
              builder: (context, child) {
                final dx = (1 - _notifDrawerCtrl.value) * 250.0;
                return Positioned(
                  right: -dx,
                  top: 0,
                  bottom: 0,
                  width: 250.0,
                  child: FadeTransition(
                    opacity: _notifDrawerFade,
                    child: child!,
                  ),
                );
              },
              child: NotificationDrawer(
                onClose: _closeNotificationDrawer,
                isEmployee: false,
              ),
            ),

            // ─── FLOATING STICKY NOTE WIDGET ────────────────────────────
            const Positioned(
              right: 24,
              bottom: 24,
              child: FloatingStickyNoteWidget(isAdmin: true),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Left Sidebar (glassmorphism) ─────────────────────────────────────────

  Widget _buildSidebar(
    BuildContext context,
    bool isDark,
    String companyName,
    String companyTagline,
    String logoUrl,
  ) {
    return SidebarContainer(
      isCollapsed: _isSidebarCollapsed,
      isDark: isDark,
      isDashboardPage: false,
      companyName: companyName,
      companyTagline: companyTagline,
      logoUrl: logoUrl,
      onToggle: _toggleSidebar,
    );
  }
}
