import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../dialogs/admin_logout_dialog.dart';
import 'sidebar_header.dart';
import 'sidebar_menu_item.dart';
import '../../providers/notification_provider.dart';
import '../../providers/workspace_chat_unread_provider.dart';

class SidebarNavigationItem {
  final String title;
  final IconData icon;
  final String route;
  final int? badgeCount;

  SidebarNavigationItem({
    required this.title,
    required this.icon,
    required this.route,
    this.badgeCount,
  });
}

class SidebarContainer extends ConsumerWidget {
  final bool isCollapsed;
  final bool isDark;
  final bool isDashboardPage;
  final String companyName;
  final String companyTagline;
  final String logoUrl;
  final VoidCallback onToggle;
  final List<SidebarNavigationItem>? items;
  final int? activeIndex;
  final VoidCallback? onLogoutTap;

  const SidebarContainer({
    super.key,
    required this.isCollapsed,
    required this.isDark,
    required this.isDashboardPage,
    required this.companyName,
    required this.companyTagline,
    required this.logoUrl,
    required this.onToggle,
    this.items,
    this.activeIndex,
    this.onLogoutTap,
  });

  static const _kAccent = Color(0xFF6366F1);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentPath = GoRouterState.of(context).uri.path;
    final width = isCollapsed ? 72.0 : 250.0;
    final isLightModeSidebar = !isDark;
    
    final unreadCount = ref.watch(notificationProvider).where((n) => !n.isRead).length;
    final unreadChatCount = ref.watch(workspaceChatUnreadProvider).totalUnread;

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
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isLightModeSidebar
              ? [
                  Colors.white.withValues(alpha: 0.92),
                  const Color(0xFFF8FAFC).withValues(alpha: 0.96),
                ]
              : [
                  const Color(0xFF0F172A).withValues(alpha: 0.90),
                  const Color(0xFF070B14).withValues(alpha: 0.96),
                ],
        ),
        border: Border(
          right: BorderSide(
            color: isLightModeSidebar
                ? const Color(0xFFE2E8F0)
                : Colors.white.withValues(alpha: 0.08),
            width: 1.2,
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
            final adminNavItems = [
              SidebarNavigationItem(title: 'Dashboard', route: '/admin', icon: LucideIcons.layoutDashboard),
              SidebarNavigationItem(title: 'Employees', route: '/admin/employees', icon: LucideIcons.users),
              SidebarNavigationItem(
                title: 'Messages',
                route: '/admin/messages',
                icon: LucideIcons.messagesSquare,
                badgeCount: unreadChatCount > 0 ? unreadChatCount : null,
              ),
              SidebarNavigationItem(title: 'Notes & Alarms', route: '/admin/notes', icon: LucideIcons.notebookPen),
              SidebarNavigationItem(title: 'Leads', route: '/admin/leads', icon: LucideIcons.userPlus),
              SidebarNavigationItem(title: 'Projects', route: '/admin/projects', icon: LucideIcons.folder),
              SidebarNavigationItem(title: 'Rock', route: '/admin/tasks', icon: LucideIcons.listTodo),
              SidebarNavigationItem(title: 'Attendance', route: '/admin/attendance', icon: LucideIcons.clock),
              SidebarNavigationItem(title: 'Leave Requests', route: '/admin/leave-requests', icon: LucideIcons.calendarDays),
              // Payment section removed (not connected to ERP, payments handled manually via banking)
              // SidebarNavigationItem(title: 'Payments', route: '/admin/payments', icon: LucideIcons.banknote),
              SidebarNavigationItem(title: 'Reports', route: '/admin/reports', icon: LucideIcons.barChart2),
              SidebarNavigationItem(title: 'Notifications', route: '/admin/notifications', icon: LucideIcons.bell, badgeCount: unreadCount),
              SidebarNavigationItem(title: 'Settings', route: '/admin/settings', icon: LucideIcons.settings),
              // Document Section intentionally hidden from sidebar (kept intact, not deleted)
              // SidebarNavigationItem(title: 'Documents', route: '/admin/documents', icon: LucideIcons.fileStack),
            ];

            final currentItems = items ?? adminNavItems;

            final calculatedActiveIndex = activeIndex ?? currentItems.indexWhere((item) {
              final route = item.route;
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
                    if (calculatedActiveIndex >= 0)
                      AnimatedPositioned(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOutCubic,
                        top: calculatedActiveIndex * 41.0 + 1.5,
                        left: 0,
                        right: 0,
                        height: 38,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                _kAccent.withValues(alpha: 0.22),
                                _kAccent.withValues(alpha: 0.10),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: _kAccent.withValues(alpha: 0.45),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: _kAccent.withValues(alpha: 0.20),
                                blurRadius: 10,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Column(
                      children: List.generate(currentItems.length, (index) {
                        final item = currentItems[index];
                        final route = item.route;
                        final title = item.title;
                        final icon = item.icon;

                        final bool isActive = index == calculatedActiveIndex;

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
                            badgeCount: item.badgeCount,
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
              onTap: onLogoutTap ?? () => showAdminLogoutDialog(context),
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
