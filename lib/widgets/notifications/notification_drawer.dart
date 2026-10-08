import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../providers/notification_provider.dart';
import '../dashboard/desktop_scroll_propagator.dart';
import '../../utils/notification_handler.dart';

/// Reusable Enterprise Notification Drawer for both Admin & Employee Dashboards.
/// Exact 380px width, Material 3 styling, hover micro-animations, grouped notifications,
/// module navigation, ESC key handler, and clear/mark-read actions.
class NotificationDrawer extends ConsumerStatefulWidget {
  final VoidCallback onClose;
  final bool isEmployee;

  const NotificationDrawer({
    super.key,
    required this.onClose,
    this.isEmployee = true,
  });

  @override
  ConsumerState<NotificationDrawer> createState() => _NotificationDrawerState();
}

class _NotificationDrawerState extends ConsumerState<NotificationDrawer> {
  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
        ref.read(notificationProvider.notifier).loadLiveNotifications();
      }
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'Attendance':
        return const Color(0xFF10B981);
      case 'Leave':
        return const Color(0xFFF59E0B);
      case 'Projects':
        return const Color(0xFF8B5CF6);
      case 'Tasks':
        return const Color(0xFF6366F1);
      case 'Salary':
        return const Color(0xFF059669);
      default:
        return const Color(0xFF3B82F6);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final allNotifications = ref.watch(notificationProvider);
    final notifications = allNotifications.where((n) => !n.isClearedFromSidebar).toList();
    final unreadCount = notifications.where((n) => !n.isRead).length;

    // Grouping
    final todayNotifs = notifications
        .where(
          (n) =>
              n.time.contains('min') ||
              n.time.contains('hour') ||
              n.time.contains('Just now'),
        )
        .toList();
    final yesterdayNotifs = notifications
        .where((n) => n.time == 'Yesterday')
        .toList();
    final earlierNotifs = notifications
        .where((n) => !todayNotifs.contains(n) && !yesterdayNotifs.contains(n))
        .toList();

    return KeyboardListener(
      focusNode: _focusNode,
      onKeyEvent: (event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          widget.onClose();
        }
      },
      child: Container(
        width: 250,
        height: double.infinity,
        margin: widget.isEmployee
            ? const EdgeInsets.only(top: 12, bottom: 12, right: 12)
            : EdgeInsets.zero,
        decoration: BoxDecoration(
          color: isDark
              ? (widget.isEmployee
                    ? const Color(0xFF1E293B)
                    : const Color(0xFF0B0F19))
              : Colors.white,
          borderRadius: widget.isEmployee
              ? BorderRadius.circular(20)
              : null,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
              blurRadius: 24,
              offset: widget.isEmployee
                  ? const Offset(0, 4)
                  : const Offset(-4, 0),
            ),
          ],
          border: widget.isEmployee
              ? Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.08),
                )
              : Border(
                  left: BorderSide(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.08),
                  ),
                ),
        ),
        child: ClipRRect(
          borderRadius: widget.isEmployee
              ? BorderRadius.circular(20)
              : BorderRadius.zero,
          child: Column(
            children: [
              // Drawer Header
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFF6366F1,
                              ).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              LucideIcons.bell,
                              color: Color(0xFF6366F1),
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Notifications",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                          ),
                          if (unreadCount > 0) ...[
                            const SizedBox(width: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF6366F1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                "$unreadCount new",
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 18),
                      onPressed: widget.onClose,
                      tooltip: 'Close (ESC)',
                      color: isDark ? Colors.white70 : Colors.black54,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              ),

              // Action Toolbar
              if (notifications.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton.icon(
                        onPressed: () => ref
                            .read(notificationProvider.notifier)
                            .markAllRead(),
                        icon: const Icon(LucideIcons.checkCheck, size: 14),
                        label: const Text(
                          "Mark all read",
                          style: TextStyle(fontSize: 11),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF6366F1),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            ref.read(notificationProvider.notifier).clearSidebarNotifications(),
                        icon: const Icon(LucideIcons.trash2, size: 14),
                        label: const Text(
                          "Clear all",
                          style: TextStyle(fontSize: 11),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: isDark
                              ? Colors.white54
                              : Colors.black54,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ],
                  ),
                ),

              const Divider(height: 1),

              // Notifications List
              Expanded(
                child: notifications.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              LucideIcons.bellOff,
                              size: 44,
                              color: isDark ? Colors.white30 : Colors.black26,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              "No notifications",
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white54 : Colors.black54,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              "You're all caught up!",
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white38 : Colors.black38,
                              ),
                            ),
                          ],
                        ),
                      )
                    : DesktopScrollPropagator(
                        childController: _scrollController,
                        child: RawScrollbar(
                          controller: _scrollController,
                          thumbColor: isDark ? Colors.white24 : Colors.black26,
                          radius: const Radius.circular(4),
                          thickness: 4,
                          child: ListView(
                            controller: _scrollController,
                            physics: const ClampingScrollPhysics(),
                            padding: const EdgeInsets.all(12),
                            children: [
                              if (todayNotifs.isNotEmpty) ...[
                                _groupHeader('Today', isDark),
                                ...todayNotifs.map(
                                  (n) => _NotificationDrawerCard(
                                    notif: n,
                                    isDark: isDark,
                                    categoryColor: _getCategoryColor(
                                      n.category,
                                    ),
                                    onTap: () {
                                      ref
                                          .read(notificationProvider.notifier)
                                          .markAsRead(n.id);
                                      widget.onClose();
                                      NotificationHandler.handleNotificationAction(context, n);
                                    },
                                  ),
                                ),
                              ],
                              if (yesterdayNotifs.isNotEmpty) ...[
                                _groupHeader('Yesterday', isDark),
                                ...yesterdayNotifs.map(
                                  (n) => _NotificationDrawerCard(
                                    notif: n,
                                    isDark: isDark,
                                    categoryColor: _getCategoryColor(
                                      n.category,
                                    ),
                                    onTap: () {
                                      ref
                                          .read(notificationProvider.notifier)
                                          .markAsRead(n.id);
                                      widget.onClose();
                                      NotificationHandler.handleNotificationAction(context, n);
                                    },
                                  ),
                                ),
                              ],
                              if (earlierNotifs.isNotEmpty) ...[
                                _groupHeader('Earlier', isDark),
                                ...earlierNotifs.map(
                                  (n) => _NotificationDrawerCard(
                                    notif: n,
                                    isDark: isDark,
                                    categoryColor: _getCategoryColor(
                                      n.category,
                                    ),
                                    onTap: () {
                                      ref
                                          .read(notificationProvider.notifier)
                                          .markAsRead(n.id);
                                      widget.onClose();
                                      NotificationHandler.handleNotificationAction(context, n);
                                    },
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
              ),

              // Footer: View All Notifications
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06),
                    ),
                  ),
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      widget.onClose();
                      final currentUri = GoRouterState.of(context).uri.toString();
                      if (currentUri.startsWith('/employee') || widget.isEmployee) {
                        context.go('/employee/notifications');
                      } else {
                        context.go('/admin/notifications');
                      }
                    },
                    icon: const Icon(LucideIcons.externalLink, size: 14),
                    label: const Text(
                      'View All Notifications',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF6366F1),
                      side: const BorderSide(color: Color(0xFF6366F1), width: 1.2),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _groupHeader(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.8,
          color: isDark ? Colors.white38 : Colors.black45,
        ),
      ),
    );
  }
}

class _NotificationDrawerCard extends StatefulWidget {
  final AppNotification notif;
  final bool isDark;
  final Color categoryColor;
  final VoidCallback onTap;

  const _NotificationDrawerCard({
    required this.notif,
    required this.isDark,
    required this.categoryColor,
    required this.onTap,
  });

  @override
  State<_NotificationDrawerCard> createState() =>
      _NotificationDrawerCardState();
}

class _NotificationDrawerCardState extends State<_NotificationDrawerCard>
    with SingleTickerProviderStateMixin {
  bool _pressed = false;
  bool _hovered = false;
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    if (!widget.notif.isRead) {
      _pulseCtrl.forward().then((_) => _pulseCtrl.reverse());
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.notif;
    final isDark = widget.isDark;
    final isUnread = !item.isRead;
    final catColor = widget.categoryColor;

    return MouseRegion(
      onEnter: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _hovered = true); }); },
      onExit: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _hovered = false); }); },
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap();
        },
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed ? 0.98 : 1.0,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            margin: const EdgeInsets.symmetric(vertical: 3),
            decoration: BoxDecoration(
              color: isUnread
                  ? (isDark
                        ? catColor.withValues(alpha: 0.08)
                        : catColor.withValues(alpha: 0.05))
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isUnread
                    ? catColor.withValues(alpha: 0.3)
                    : Colors.transparent,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Stack(
                children: [
                  Material(
                    color: Colors.transparent,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: catColor.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(item.icon, color: catColor, size: 16),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.title,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: isUnread
                                              ? FontWeight.bold
                                              : FontWeight.w600,
                                          color: isDark
                                              ? Colors.white
                                              : Colors.black87,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      item.time,
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: isDark
                                            ? Colors.white38
                                            : Colors.black38,
                                      ),
                                    ),
                                    if (isUnread)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          left: 8.0,
                                        ),
                                        child: AnimatedBuilder(
                                          animation: _pulseCtrl,
                                          builder: (context, child) {
                                            return Transform.scale(
                                              scale:
                                                  1.0 +
                                                  (_pulseCtrl.value * 0.4),
                                              child: child,
                                            );
                                          },
                                          child: Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              color: catColor,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                if (item.message.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    item.message,
                                    style: TextStyle(
                                      fontSize: 11,
                                      height: 1.3,
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black87,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: catColor.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    item.category,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: catColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ), // closes Material
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 3,
                      color: _hovered ? catColor : Colors.transparent,
                    ),
                  ),
                ],
              ), // closes Stack
            ), // closes ClipRRect
          ), // closes AnimatedContainer
        ), // closes AnimatedScale
      ), // closes GestureDetector
    );
  }
}
