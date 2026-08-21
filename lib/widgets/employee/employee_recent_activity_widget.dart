import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../providers/activity_log_provider.dart';
import '../../models/activity_log_model.dart';
import '../dashboard/desktop_scroll_propagator.dart';

/// Employee Recent Activity Widget — Displays up to 10 employee activity records
/// with fixed card height (320px), internal scroll using DesktopScrollPropagator,
/// background highlight on hover, timestamp highlight, and entry fade animations.
class EmployeeRecentActivityWidget extends ConsumerStatefulWidget {
  const EmployeeRecentActivityWidget({super.key});

  @override
  ConsumerState<EmployeeRecentActivityWidget> createState() =>
      _EmployeeRecentActivityWidgetState();
}

class _EmployeeRecentActivityWidgetState
    extends ConsumerState<EmployeeRecentActivityWidget> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  String _getTimeAgo(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return DateFormat('MMM d').format(date);
  }

  IconData _getIconForModule(String module) {
    switch (module.toLowerCase()) {
      case 'task management':
      case 'tasks':
        return LucideIcons.checkSquare;
      case 'attendance':
        return LucideIcons.clock;
      case 'leave management':
      case 'leave':
        return LucideIcons.calendarOff;
      case 'project management':
      case 'projects':
        return LucideIcons.briefcase;
      default:
        return LucideIcons.activity;
    }
  }

  Color _getColorForModule(String module) {
    switch (module.toLowerCase()) {
      case 'task management':
      case 'tasks':
        return const Color(0xFF6366F1);
      case 'attendance':
        return const Color(0xFF10B981);
      case 'leave management':
      case 'leave':
        return const Color(0xFFF59E0B);
      case 'project management':
      case 'projects':
        return const Color(0xFF8B5CF6);
      default:
        return const Color(0xFF3B82F6);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final logs = ref.watch(activityLogProvider).take(10).toList();

    return Container(
      width: double.infinity,
      height: 320,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.05),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF3B82F6).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  LucideIcons.activity,
                  color: Color(0xFF3B82F6),
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                "Recent Activity",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                ),
              ),
              const Spacer(),
              Text(
                '${logs.length} events',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white54 : Colors.black45,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Activity List
          if (logs.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  "No recent activity.",
                  style: TextStyle(
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: DesktopScrollPropagator(
                childController: _scrollController,
                child: RawScrollbar(
                  controller: _scrollController,
                  thumbColor: isDark ? Colors.white24 : Colors.black26,
                  radius: const Radius.circular(4),
                  thickness: 4,
                  child: ListView.separated(
                    controller: _scrollController,
                    physics: const ClampingScrollPhysics(),
                    itemCount: logs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final log = logs[index];
                      final icon = _getIconForModule(log.module);
                      final color = _getColorForModule(log.module);
                      final timeStr = _getTimeAgo(log.timestamp);
                      return _ActivityRow(
                        log: log,
                        icon: icon,
                        color: color,
                        timeStr: timeStr,
                        isDark: isDark,
                      );
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ActivityRow extends StatefulWidget {
  final ActivityLogModel log;
  final IconData icon;
  final Color color;
  final String timeStr;
  final bool isDark;

  const _ActivityRow({
    required this.log,
    required this.icon,
    required this.color,
    required this.timeStr,
    required this.isDark,
  });

  @override
  State<_ActivityRow> createState() => _ActivityRowState();
}

class _ActivityRowState extends State<_ActivityRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: _hovered
              ? (isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : const Color(0xFFF8FAFC))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: _hovered
                ? widget.color.withValues(alpha: 0.2)
                : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: widget.color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(widget.icon, color: widget.color, size: 14),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.log.description,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : const Color(0xFF1E293B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    widget.log.module,
                    style: TextStyle(
                      fontSize: 10,
                      color: isDark ? Colors.white54 : Colors.black45,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                widget.timeStr,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: _hovered
                      ? widget.color
                      : (isDark ? Colors.white54 : Colors.black54),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
