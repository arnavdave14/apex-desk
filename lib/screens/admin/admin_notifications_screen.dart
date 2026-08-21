import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../providers/notification_provider.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';
import '../../widgets/premium/premium_search_field.dart';
import '../../theme/app_colors.dart';
import '../../utils/notification_handler.dart';

class AdminNotificationsScreen extends ConsumerStatefulWidget {
  const AdminNotificationsScreen({super.key});

  @override
  ConsumerState<AdminNotificationsScreen> createState() => _AdminNotificationsScreenState();
}

class _AdminNotificationsScreenState extends ConsumerState<AdminNotificationsScreen> {
  String _searchQuery = '';
  String _selectedFilter = 'All';
  String? _expandedNotificationId;

  final List<String> _filters = [
    'All', 'Unread', 'Attendance', 'Leave', 'Leads', 'Payments', 'Tasks', 'System'
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final notifications = ref.watch(notificationProvider);
    final unreadCount = notifications.where((n) => !n.isRead).length;

    // Apply Filters
    var filtered = notifications.where((n) {
      if (_selectedFilter == 'Unread' && n.isRead) return false;
      if (_selectedFilter != 'All' && _selectedFilter != 'Unread') {
        // map category slightly if needed, but our categories match mostly
        final catMatches = n.category.toLowerCase() == _selectedFilter.toLowerCase();
        // Fallback for "Tasks" vs "Projects" mock data difference
        final isTaskProject = (_selectedFilter == 'Tasks' && n.category == 'Projects');
        if (!catMatches && !isTaskProject) return false;
      }
      return true;
    }).toList();

    // Apply Search
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      filtered = filtered.where((n) {
        return n.title.toLowerCase().contains(q) ||
               n.message.toLowerCase().contains(q) ||
               n.category.toLowerCase().contains(q);
      }).toList();
    }

    // Grouping
    final today = <AppNotification>[];
    final yesterday = <AppNotification>[];
    final earlier = <AppNotification>[];

    for (var n in filtered) {
      final t = n.time.toLowerCase();
      if (t.contains('min') || t.contains('hour') || t.contains('today')) {
        today.add(n);
      } else if (t.contains('yesterday')) {
        yesterday.add(n);
      } else {
        earlier.add(n);
      }
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(isDark, unreadCount),
          _buildToolbar(isDark),
          Expanded(
            child: filtered.isEmpty
                ? _buildEmptyState(isDark)
                : ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      if (today.isNotEmpty) _buildGroup('TODAY', today, isDark),
                      if (yesterday.isNotEmpty) _buildGroup('YESTERDAY', yesterday, isDark),
                      if (earlier.isNotEmpty) _buildGroup('EARLIER', earlier, isDark),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(bool isDark, int unreadCount) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                'Notifications',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              unreadCount == 0
                  ? TextButton.icon(
                      onPressed: null,
                      icon: const Icon(LucideIcons.check, size: 16),
                      label: const Text('All caught up'),
                      style: TextButton.styleFrom(
                        disabledForegroundColor: isDark ? Colors.white38 : Colors.black38,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        minimumSize: const Size(0, 32),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                    )
                  : TextButton.icon(
                      onPressed: () {
                        ref.read(notificationProvider.notifier).markAllRead();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('All notifications marked as read.'),
                            behavior: SnackBarBehavior.floating,
                            duration: Duration(seconds: 2),
                          ),
                        );
                      },
                      icon: const Icon(LucideIcons.check, size: 16),
                      label: const Text('Mark all as read'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        minimumSize: const Size(0, 32),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                    ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Stay updated with important activity across your office.',
            style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Search
          Expanded(
            flex: 3,
            child: PremiumSearchField(
              hintText: 'Search notifications...',
              isDark: isDark,
              height: 36,
              borderRadius: 999,
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
          ),
          const SizedBox(width: 12),
          // Filters
          Expanded(
            flex: 4,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _filters.map((filter) {
                  final isSelected = _selectedFilter == filter;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: SizedBox(
                      height: 36,
                      child: ChoiceChip(
                        label: Text(filter),
                        selected: isSelected,
                        onSelected: (val) {
                          if (val) setState(() => _selectedFilter = filter);
                        },
                        labelStyle: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : (isDark ? Colors.white70 : Colors.black87),
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                          fontSize: 13,
                        ),
                        selectedColor: AppColors.primary,
                        backgroundColor: Theme.of(context).cardColor,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side: BorderSide(
                            color: isSelected ? AppColors.primary : (isDark ? Colors.white10 : Colors.black12),
                          ),
                        ),
                        showCheckmark: false,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroup(String title, List<AppNotification> items, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8, top: 12),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ),
        ),
        ...items.map((n) => _NotificationCard(
              notification: n,
              isDark: isDark,
              isExpanded: _expandedNotificationId == n.id,
              onToggleExpand: () {
                setState(() {
                  _expandedNotificationId = _expandedNotificationId == n.id ? null : n.id;
                });
              },
            )),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.02),
              shape: BoxShape.circle,
            ),
            child: Icon(
              LucideIcons.bellRing,
              size: 48,
              color: isDark ? Colors.white24 : Colors.black26,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            _searchQuery.isNotEmpty || _selectedFilter != 'All'
                ? 'No notifications found.'
                : 'No notifications',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _searchQuery.isNotEmpty || _selectedFilter != 'All'
                ? 'Try adjusting your filters or search query.'
                : "You're all caught up.",
            style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationCard extends ConsumerStatefulWidget {
  final AppNotification notification;
  final bool isDark;
  final bool isExpanded;
  final VoidCallback onToggleExpand;

  const _NotificationCard({
    required this.notification,
    required this.isDark,
    required this.isExpanded,
    required this.onToggleExpand,
  });

  @override
  ConsumerState<_NotificationCard> createState() => _NotificationCardState();
}

class _NotificationCardState extends ConsumerState<_NotificationCard> {
  Widget _buildHoverAction(IconData icon, String tooltip, VoidCallback onTap, bool isDark) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(icon, size: 16, color: isDark ? Colors.white54 : Colors.black54),
          ),
        ),
      ),
    );
  }

  String _getActionLabel(String category) {
    switch (category) {
      case 'Leads': return 'View Lead';
      case 'Leave': return 'Review Leave';
      case 'Attendance': return 'View Attendance';
      case 'Payments': return 'View Payment';
      case 'Tasks': return 'View Task';
      default: return 'View Details';
    }
  }

  IconData _getActionIcon(String category) {
    switch (category) {
      case 'Leads': return LucideIcons.userPlus;
      case 'Leave': return LucideIcons.calendar;
      case 'Attendance': return LucideIcons.clock;
      case 'Payments': return LucideIcons.creditCard;
      case 'Tasks': return LucideIcons.checkSquare;
      default: return LucideIcons.arrowRight;
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.notification;
    final isUnread = !n.isRead;
    
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        onTap: () {
          ref.read(notificationProvider.notifier).markAsRead(n.id);
          widget.onToggleExpand();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: isUnread 
              ? (widget.isDark ? AppColors.primary.withValues(alpha: 0.1) : AppColors.primary.withValues(alpha: 0.05))
              : Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isUnread
                  ? AppColors.primary.withValues(alpha: 0.3)
                  : Colors.transparent,
            ),
          ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Icon
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _getCategoryColor(n.category, widget.isDark).withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    n.icon,
                    size: 18,
                    color: _getCategoryColor(n.category, widget.isDark),
                  ),
                ),
                const SizedBox(width: 14),
                // Content
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              n.title,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: isUnread ? FontWeight.w700 : FontWeight.w600,
                                color: widget.isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                          ),
                          AnimatedCrossFade(
                            firstChild: Text(n.time, style: TextStyle(fontSize: 12, color: widget.isDark ? Colors.white54 : Colors.black54)),
                            secondChild: Icon(LucideIcons.chevronUp, size: 16, color: widget.isDark ? Colors.white54 : Colors.black54),
                            crossFadeState: widget.isExpanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                            duration: const Duration(milliseconds: 200),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeInOut,
                        alignment: Alignment.topCenter,
                        child: Text(
                          n.message,
                          maxLines: widget.isExpanded ? null : 1,
                          overflow: widget.isExpanded ? null : TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            color: widget.isDark ? Colors.white70 : Colors.black87,
                            height: 1.3,
                          ),
                        ),
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeInOut,
                        alignment: Alignment.topCenter,
                        child: widget.isExpanded
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8, bottom: 12),
                                    child: Divider(color: widget.isDark ? Colors.white10 : Colors.black12, height: 1),
                                  ),
                                  Text(
                                    'Received: ${n.time}',
                                    style: TextStyle(fontSize: 13, color: widget.isDark ? Colors.white54 : Colors.black54),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Category: ${n.category}',
                                    style: TextStyle(fontSize: 13, color: widget.isDark ? Colors.white54 : Colors.black54),
                                  ),
                                  if (n.destination != null && n.category != 'System') ...[
                                    const SizedBox(height: 16),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: TextButton.icon(
                                        onPressed: () {
                                          NotificationHandler.handleNotificationAction(context, n);
                                        },
                                        icon: Icon(_getActionIcon(n.category), size: 16),
                                        label: Text(_getActionLabel(n.category)),
                                        style: TextButton.styleFrom(
                                          foregroundColor: AppColors.primary,
                                          backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                // Unread Dot & Actions
                SizedBox(
                  width: 70, // Fixed width prevents layout shift on hover
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (isUnread)
                        Container(
                          width: 8,
                          height: 8,
                          margin: const EdgeInsets.only(bottom: 8, top: 4, right: 4),
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildHoverAction(
                            isUnread ? LucideIcons.checkCircle : LucideIcons.cornerUpLeft,
                            isUnread ? 'Mark as read' : 'Mark as unread',
                            () {
                              if (isUnread) {
                                ref.read(notificationProvider.notifier).markAsRead(n.id);
                              } else {
                                ref.read(notificationProvider.notifier).markAsUnread(n.id);
                              }
                            },
                            widget.isDark,
                          ),
                          const SizedBox(width: 2),
                          _buildHoverAction(
                            LucideIcons.trash2,
                            'Delete',
                            () async {
                              if (widget.isExpanded) widget.onToggleExpand();
                              
                              final confirmed = await showDeleteConfirmationDialog(
                                context,
                                title: 'Delete Notification',
                                message: 'Are you sure you want to delete this notification?',
                              );

                              if (confirmed == true) {
                                ref.read(notificationProvider.notifier).deleteNotification(n.id);
                              }
                            },
                            widget.isDark,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  }

  Widget _buildBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
          color: color,
        ),
      ),
    );
  }

  Color _getCategoryColor(String cat, bool isDark) {
    switch (cat.toLowerCase()) {
      case 'leads': return Colors.blue;
      case 'leave': return Colors.orange;
      case 'attendance': return Colors.teal;
      case 'payments': case 'finance': return Colors.green;
      case 'projects': case 'tasks': return Colors.purple;
      case 'system': return Colors.grey;
      default: return AppColors.primary;
    }
  }
}
