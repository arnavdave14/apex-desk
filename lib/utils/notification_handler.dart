import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../providers/notification_provider.dart';

class NotificationHandler {
  static void handleNotificationAction(BuildContext context, AppNotification notif) {
    final category = notif.category.toLowerCase();
    final entityType = notif.entityType?.toLowerCase() ?? _inferEntityType(category, notif.title);
    final entityId = notif.entityId ?? _inferEntityId(notif);

    if (entityId == null || entityId.isEmpty || entityType == 'system') {
      if (notif.destination != null && notif.destination!.isNotEmpty) {
        context.go(notif.destination!);
      }
      return;
    }

    final currentPath = GoRouterState.of(context).uri.path;
    final isEmployeePath = currentPath.startsWith('/employee');

    switch (entityType) {
      case 'lead':
        if (isEmployeePath) {
          context.go('/employee/leads?targetId=$entityId');
        } else {
          context.go('/admin/leads?targetId=$entityId');
        }
        break;

      case 'leave':
        if (isEmployeePath) {
          context.go('/employee/leave?targetId=$entityId');
        } else {
          context.go('/admin/leave-requests?targetId=$entityId');
        }
        break;

      case 'attendance':
        if (isEmployeePath) {
          context.go('/employee/attendance?targetId=$entityId');
        } else {
          context.go('/admin/attendance?targetId=$entityId');
        }
        break;

      case 'payment':
        if (isEmployeePath) {
          context.go('/employee/salary');
        } else {
          context.go('/admin/reports');
        }
        break;

      case 'project_chat':
      case 'chat':
      case 'messages':
        if (isEmployeePath) {
          context.go('/employee/messages?targetId=$entityId');
        } else {
          context.go('/admin/messages?targetId=$entityId');
        }
        break;

      case 'project':
      case 'task':
        if (isEmployeePath) {
          context.go('/employee/projects?targetId=$entityId');
        } else {
          context.go('/admin/projects?targetId=$entityId');
        }
        break;

      case 'employee':
        context.go('/admin/employees?targetId=$entityId');
        break;

      case 'document':
      case 'documents':
        context.go('/admin/documents');
        break;

      default:
        if (notif.destination != null && notif.destination!.isNotEmpty) {
          context.go(notif.destination!);
        }
        break;
    }
  }

  static String _inferEntityType(String category, String title) {
    final t = title.toLowerCase();
    if (category.contains('lead') || t.contains('lead')) return 'lead';
    if (category.contains('leave') || t.contains('leave')) return 'leave';
    if (category.contains('attendance') || t.contains('attendance')) return 'attendance';
    if (category.contains('payment') || t.contains('payment')) return 'payment';
    if (category.contains('project') || category.contains('task') || t.contains('task')) return 'project';
    if (category.contains('document') || t.contains('document')) return 'document';
    if (category.contains('employee')) return 'employee';
    return 'system';
  }

  static String? _inferEntityId(AppNotification notif) {
    if (notif.id == 'notif_101') return '101'; // Dr. Shalini Kothari
    if (notif.id == 'notif_102') return '101'; // Divya Nair Leave Request (ID 101)
    if (notif.id == 'notif_103') return 'EMP013'; // Divya Nair Attendance
    if (notif.id == 'notif_104') return 'pay_101'; // Payment
    if (notif.id == 'notif_105') return 'proj_1'; // Project
    return null;
  }
}
