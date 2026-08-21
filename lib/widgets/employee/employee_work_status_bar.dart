import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../providers/today_tasks_provider.dart';
import '../../providers/projects_provider.dart';

/// Employee Work Status Bar — Replaces the Admin System Status section at the
/// bottom of the Employee Dashboard. Displays Clock In time, LIVE Working Hours
/// ticker updating every second, Pending Tasks, Running Projects, and Leave Balance.
class EmployeeWorkStatusBar extends ConsumerStatefulWidget {
  const EmployeeWorkStatusBar({super.key});

  @override
  ConsumerState<EmployeeWorkStatusBar> createState() =>
      _EmployeeWorkStatusBarState();
}

class _EmployeeWorkStatusBarState extends ConsumerState<EmployeeWorkStatusBar> {
  Timer? _tickerTimer;
  bool _isHovered = false;

  final DateTime _clockInTime = DateTime.now().subtract(
    const Duration(hours: 4, minutes: 12, seconds: 35),
  );
  final Duration _breakDuration = const Duration(minutes: 30);

  @override
  void initState() {
    super.initState();
    _tickerTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tickerTimer?.cancel();
    super.dispose();
  }

  Duration get _currentWorkingHours {
    final elapsed = DateTime.now().difference(_clockInTime);
    final worked = elapsed - _breakDuration;
    return worked.isNegative ? Duration.zero : worked;
  }

  String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);
    return '${hours.toString().padLeft(2, '0')}h ${minutes.toString().padLeft(2, '0')}m ${seconds.toString().padLeft(2, '0')}s';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop = MediaQuery.of(context).size.width > 1000;
    final taskStats = ref.watch(taskStatsProvider);
    final projects = ref.watch(employeeProjectsProvider);

    final pendingTasksCount =
        taskStats.personalPending + taskStats.assignedPending;
    final runningProjectsCount = projects
        .where((p) => p.status == 'Running' || p.status == 'In Progress')
        .length;
    final workingHoursStr = _formatDuration(_currentWorkingHours);
    final clockInStr = DateFormat('h:mm a').format(_clockInTime);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _isHovered
                ? (isDark
                      ? Colors.white.withValues(alpha: 0.15)
                      : Colors.black.withValues(alpha: 0.15))
                : (isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.black.withValues(alpha: 0.05)),
          ),
          boxShadow: [
            if (_isHovered)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
          ],
        ),
        child: isDesktop
            ? Row(
                children: [
                  Expanded(
                    child: _buildItem(
                      "Clock In",
                      clockInStr,
                      LucideIcons.logIn,
                      const Color(0xFF10B981),
                      isDark,
                    ),
                  ),
                  Expanded(
                    child: _buildItem(
                      "Working Hours (Live)",
                      workingHoursStr,
                      LucideIcons.timer,
                      const Color(0xFF3B82F6),
                      isDark,
                    ),
                  ),
                  Expanded(
                    child: _buildItem(
                      "Pending Tasks",
                      "$pendingTasksCount Tasks",
                      LucideIcons.checkSquare,
                      const Color(0xFF6366F1),
                      isDark,
                    ),
                  ),
                  Expanded(
                    child: _buildItem(
                      "Running Projects",
                      "$runningProjectsCount Projects",
                      LucideIcons.briefcase,
                      const Color(0xFF8B5CF6),
                      isDark,
                    ),
                  ),
                  Expanded(
                    child: _buildItem(
                      "Leave Balance",
                      "14 Days Left",
                      LucideIcons.calendarOff,
                      const Color(0xFFF59E0B),
                      isDark,
                    ),
                  ),
                ],
              )
            : Wrap(
                spacing: 24,
                runSpacing: 16,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  _buildItem(
                    "Clock In",
                    clockInStr,
                    LucideIcons.logIn,
                    const Color(0xFF10B981),
                    isDark,
                  ),
                  _buildItem(
                    "Working Hours (Live)",
                    workingHoursStr,
                    LucideIcons.timer,
                    const Color(0xFF3B82F6),
                    isDark,
                  ),
                  _buildItem(
                    "Pending Tasks",
                    "$pendingTasksCount Tasks",
                    LucideIcons.checkSquare,
                    const Color(0xFF6366F1),
                    isDark,
                  ),
                  _buildItem(
                    "Running Projects",
                    "$runningProjectsCount Projects",
                    LucideIcons.briefcase,
                    const Color(0xFF8B5CF6),
                    isDark,
                  ),
                  _buildItem(
                    "Leave Balance",
                    "14 Days Left",
                    LucideIcons.calendarOff,
                    const Color(0xFFF59E0B),
                    isDark,
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildItem(
    String label,
    String value,
    IconData icon,
    Color color,
    bool isDark,
  ) {
    return Tooltip(
      message: "$label: $value",
      waitDuration: const Duration(milliseconds: 300),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  ),
                ),
                Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
