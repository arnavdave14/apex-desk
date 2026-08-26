import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dialogs/admin_logout_dialog.dart';
import 'sidebar_header.dart';
import 'sidebar_menu_item.dart';
import '../../providers/notification_provider.dart';

class SidebarContainer extends ConsumerWidget {
  final bool isCollapsed;
  final bool isDark;
  final bool isDashboardPage;
  final String companyName;
  final String companyTagline;
  final String logoUrl;
  final VoidCallback onToggle;

  const SidebarContainer({
    super.key,
    required this.isCollapsed,
    required this.isDark,
    required this.isDashboardPage,
    required this.companyName,
    required this.companyTagline,
    required this.logoUrl,
    required this.onToggle,
  });

  static const _kAccent = Color(0xFF6366F1);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentPath = GoRouterState.of(context).uri.path;
    final width = isCollapsed ? 72.0 : 250.0;
    final isLightModeSidebar = !isDark;
    
    final unreadCount = ref.watch(notificationProvider).where((n) => !n.isRead).length;

    final navItems = [
      {
        'title': 'Dashboard',
        'route': '/admin',
        'icon': LucideIcons.layoutDashboard,
      },
      {
        'title': 'Employees',
        'route': '/admin/employees',
        'icon': LucideIcons.users,
      },
      {'title': 'Leads', 'route': '/admin/leads', 'icon': LucideIcons.userPlus},
      {
        'title': 'Projects',
        'route': '/admin/projects',
        'icon': LucideIcons.folder,
      },
      {
        'title': 'Attendance',
        'route': '/admin/attendance',
        'icon': LucideIcons.clock,
      },
      {
        'title': 'Leave Requests',
        'route': '/admin/leave-requests',
        'icon': LucideIcons.calendarDays,
      },
      {
        'title': 'Payments',
        'route': '/admin/payments',
        'icon': LucideIcons.banknote,
      },
      {
        'title': 'Reports',
        'route': '/admin/reports',
        'icon': LucideIcons.barChart2,
      },
      {
        'title': 'Notifications',
        'route': '/admin/notifications',
        'icon': LucideIcons.bell,
      },
      {
        'title': 'Settings',
        'route': '/admin/settings',
        'icon': LucideIcons.settings,
      },
      {
        'title': 'Documents',
        'route': '/admin/documents',
        'icon': LucideIcons.fileStack,
      },
    ];

    final sidebarTextColor = isLightModeSidebar ? const Color(0xFF0F172A) : Colors.white;
    final sidebarSubtleColor = isLightModeSidebar ? const Color(0xFF64748B) : Colors.white70;
    final sidebarDivider = isLightModeSidebar ? const Color(0xFFE2E8F0) : Colors.white.withValues(alpha: 0.1);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeInOutCubic,
      width: width,
      height: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: isLightModeSidebar ? Colors.white : const Color(0xFF0B0F19),
        border: Border(
          right: BorderSide(
            color: isLightModeSidebar
                ? const Color(0xFFE2E8F0)
                : Colors.white.withValues(alpha: 0.05),
            width: 1,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SidebarHeader(
            isCollapsed: isCollapsed,
            companyName: companyName,
            companyTagline: companyTagline,
            logoUrl: logoUrl,
            sidebarTextColor: sidebarTextColor,
            sidebarSubtleColor: sidebarSubtleColor,
            onToggle: onToggle,
          ),
          const SizedBox(height: 8),
          (() {
            final activeIndex = navItems.indexWhere((item) {
              final route = item['route'] as String;
              if (route == '/admin') {
                return currentPath == '/admin' || currentPath == '/admin/';
              }
              if (route == '/admin/leave-requests') {
                return currentPath == '/admin/leave-requests' ||
                    currentPath.startsWith('/admin/leave-requests/') ||
                    currentPath == '/admin/leaves' ||
                    currentPath.startsWith('/admin/leaves/');
              }
              return currentPath == route || currentPath.startsWith('$route/');
            });

            return Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Stack(
                  children: [
                    if (activeIndex >= 0)
                      AnimatedPositioned(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOutCubic,
                        top: activeIndex * 41.0 + 1.5,
                        left: 0,
                        right: 0,
                        height: 38,
                        child: Container(
                          decoration: BoxDecoration(
                            color: _kAccent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: _kAccent.withValues(alpha: 0.35),
                              width: 1,
                            ),
                          ),
                        ),
                      ),
                    Column(
                      children: List.generate(navItems.length, (index) {
                        final item = navItems[index];
                        final route = item['route'] as String;
                        final title = item['title'] as String;
                        final icon = item['icon'] as IconData;

                        final bool isActive = index == activeIndex;

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 1.5),
                          child: SidebarMenuItem(
                            title: title,
                            icon: icon,
                            isActive: isActive,
                            isCollapsed: isCollapsed,
                            accent: _kAccent,
                            onTap: () => context.go(route),
                            isLightMode: isLightModeSidebar,
                            badgeCount: title == 'Notifications' ? unreadCount : null,
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            );
          })(),
          Divider(height: 1, color: sidebarDivider),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
            child: SidebarMenuItem(
              title: 'Logout',
              icon: LucideIcons.logOut,
              isActive: false,
              isCollapsed: isCollapsed,
              accent: const Color(0xFFEF4444),
              onTap: () => showAdminLogoutDialog(context),
              titleColor: const Color(0xFFEF4444),
              isLightMode: isLightModeSidebar,
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
