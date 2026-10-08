import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/activity_log_model.dart';

/// Progressive timestamp formatter following core design requirements:
/// < 1 minute: "Just now"
/// 1–59 minutes: "5m ago", "32m ago"
/// 1–23 hours: "2h ago", "8h ago"
/// Previous day: "Yesterday"
/// 2–6 days: "2 days ago", "5 days ago"
/// Older activity: "18 Sep, 10:32 AM"
String formatActivityTimestamp(DateTime timestamp) {
  final now = DateTime.now();
  final diff = now.difference(timestamp);

  // If clock skew or less than 60 seconds
  if (diff.isNegative || diff.inSeconds < 60) {
    return 'Just now';
  }

  // 1–59 minutes
  if (diff.inMinutes < 60) {
    return '${diff.inMinutes}m ago';
  }

  // 1–23 hours
  if (diff.inHours < 24) {
    return '${diff.inHours}h ago';
  }

  // Previous day
  final todayMidnight = DateTime(now.year, now.month, now.day);
  final yesterdayMidnight = todayMidnight.subtract(const Duration(days: 1));
  if (timestamp.isAfter(yesterdayMidnight) && timestamp.isBefore(todayMidnight)) {
    return 'Yesterday';
  }
  if (diff.inDays == 1) {
    return 'Yesterday';
  }

  // 2–6 days
  if (diff.inDays >= 2 && diff.inDays <= 6) {
    return '${diff.inDays} days ago';
  }

  // Older activity: "18 Sep, 10:32 AM"
  return DateFormat('dd MMM, hh:mm a').format(timestamp);
}

/// Category enumeration for Recent Activity filtering
enum ActivityCategory {
  all,
  tasks,
  projects,
  leaves,
  attendance,
  documents,
}

/// Identifies the category of an activity log using both module and description
ActivityCategory getLogCategory(ActivityLogModel log) {
  final m = log.module.trim().toLowerCase();
  final d = log.description.trim().toLowerCase();

  if (m.contains('task') || d.contains('task')) {
    return ActivityCategory.tasks;
  }
  if (m.contains('project') || d.contains('project')) {
    return ActivityCategory.projects;
  }
  if (m.contains('leave') || d.contains('leave')) {
    return ActivityCategory.leaves;
  }
  if (m.contains('attend') ||
      m.contains('punch') ||
      m.contains('clock') ||
      d.contains('punch in') ||
      d.contains('punch out') ||
      d.contains('attendance') ||
      d.contains('clocked in') ||
      d.contains('clocked out')) {
    return ActivityCategory.attendance;
  }
  if (m.contains('doc') ||
      m.contains('file') ||
      d.contains('document') ||
      d.contains('file uploaded')) {
    return ActivityCategory.documents;
  }

  return ActivityCategory.all;
}

/// Checks whether a log item matches the active filter option
bool matchesActivityFilter(ActivityLogModel log, String filter) {
  if (filter == 'All') return true;
  final category = getLogCategory(log);
  switch (filter) {
    case 'Tasks':
      return category == ActivityCategory.tasks;
    case 'Projects':
      return category == ActivityCategory.projects;
    case 'Leaves':
      return category == ActivityCategory.leaves;
    case 'Attendance':
      return category == ActivityCategory.attendance;
    case 'Documents':
      return category == ActivityCategory.documents;
    default:
      return true;
  }
}

/// Returns a human-friendly secondary category context name
String getCategoryDisplayName(ActivityLogModel log) {
  final cat = getLogCategory(log);
  switch (cat) {
    case ActivityCategory.tasks:
      return 'Task Management';
    case ActivityCategory.projects:
      return 'Project Management';
    case ActivityCategory.leaves:
      return 'Leave Management';
    case ActivityCategory.attendance:
      return 'Attendance';
    case ActivityCategory.documents:
      return 'Document Management';
    case ActivityCategory.all:
      if (log.module.isNotEmpty &&
          log.module.toLowerCase() != 'general' &&
          log.module.toLowerCase() != 'action') {
        return log.module;
      }
      return 'Operations';
  }
}

/// Returns the iconic representation for an activity log module
IconData getIconForLog(ActivityLogModel log) {
  final cat = getLogCategory(log);
  switch (cat) {
    case ActivityCategory.tasks:
      return LucideIcons.checkSquare;
    case ActivityCategory.projects:
      return LucideIcons.briefcase;
    case ActivityCategory.leaves:
      return LucideIcons.calendarOff;
    case ActivityCategory.attendance:
      return LucideIcons.clock;
    case ActivityCategory.documents:
      return LucideIcons.fileText;
    case ActivityCategory.all:
      final m = log.module.toLowerCase();
      if (m.contains('employee') || m.contains('user')) return LucideIcons.userPlus;
      if (m.contains('lead')) return LucideIcons.userCheck;
      if (m.contains('report')) return LucideIcons.barChart2;
      return LucideIcons.activity;
  }
}

/// Returns the primary theme accent color for an activity log module
Color getColorForLog(ActivityLogModel log) {
  final cat = getLogCategory(log);
  switch (cat) {
    case ActivityCategory.tasks:
      return const Color(0xFF6366F1); // Indigo
    case ActivityCategory.projects:
      return const Color(0xFF8B5CF6); // Purple / Violet
    case ActivityCategory.leaves:
      return const Color(0xFFF59E0B); // Amber
    case ActivityCategory.attendance:
      return const Color(0xFF10B981); // Emerald Green
    case ActivityCategory.documents:
      return const Color(0xFF3B82F6); // Blue
    case ActivityCategory.all:
      final m = log.module.toLowerCase();
      if (m.contains('employee')) return const Color(0xFF10B981);
      if (m.contains('lead')) return const Color(0xFFF59E0B);
      if (m.contains('report')) return const Color(0xFF3B82F6);
      return const Color(0xFF64748B); // Slate
  }
}

/// Navigates safely to the corresponding module destination if one exists
void navigateToActivityEntity(
  BuildContext context,
  ActivityLogModel log, {
  required bool isAdmin,
}) {
  final cat = getLogCategory(log);
  try {
    if (isAdmin) {
      switch (cat) {
        case ActivityCategory.tasks:
          context.push('/admin/tasks');
          break;
        case ActivityCategory.projects:
          context.push('/admin/projects');
          break;
        case ActivityCategory.leaves:
          context.push('/admin/leaves');
          break;
        case ActivityCategory.attendance:
          context.push('/admin/attendance');
          break;
        case ActivityCategory.documents:
          context.push('/admin/documents');
          break;
        case ActivityCategory.all:
          final m = log.module.toLowerCase();
          if (m.contains('employee')) {
            context.push('/admin/employees');
          } else if (m.contains('lead')) {
            context.push('/admin/leads');
          } else if (m.contains('report')) {
            context.push('/admin/reports');
          }
          break;
      }
    } else {
      switch (cat) {
        case ActivityCategory.tasks:
          context.push('/employee/tasks');
          break;
        case ActivityCategory.projects:
          context.push('/employee/projects');
          break;
        case ActivityCategory.leaves:
          context.push('/employee/leave');
          break;
        case ActivityCategory.attendance:
          context.push('/employee/attendance');
          break;
        case ActivityCategory.documents:
          context.push('/employee/projects');
          break;
        case ActivityCategory.all:
          break;
      }
    }
  } catch (e) {
    debugPrint("Navigation error for activity log: $e");
  }
}
