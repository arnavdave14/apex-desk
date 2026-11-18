import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/api_config.dart';
import 'auth_provider.dart';

class AppNotification {
  final String id;
  final String title;
  final String message;
  final String time;
  final IconData icon;
  final String category; // 'Attendance', 'Leave', 'Leads', 'Quotations', 'Projects', 'System', 'Payments', 'Tasks'
  final bool isRead;
  final bool isClearedFromSidebar;
  final String? destination;
  final String priority; // 'Critical', 'Important', 'Normal', 'Info'
  final String? entityType; // 'lead', 'leave', 'attendance', 'payment', 'project', 'task', 'employee', 'system'
  final String? entityId; // Unique target record ID

  AppNotification({
    String? id,
    required this.title,
    this.message = '',
    required this.time,
    required this.icon,
    this.category = 'System',
    this.isRead = false,
    this.isClearedFromSidebar = false,
    this.destination,
    this.priority = 'Normal',
    this.entityType,
    this.entityId,
  }) : id = id ?? 'notif_${DateTime.now().microsecondsSinceEpoch}';

  AppNotification copyWith({
    bool? isRead,
    bool? isClearedFromSidebar,
    String? destination,
    String? priority,
    String? entityType,
    String? entityId,
  }) {
    return AppNotification(
      id: id,
      title: title,
      message: message,
      time: time,
      icon: icon,
      category: category,
      isRead: isRead ?? this.isRead,
      isClearedFromSidebar: isClearedFromSidebar ?? this.isClearedFromSidebar,
      destination: destination ?? this.destination,
      priority: priority ?? this.priority,
      entityType: entityType ?? this.entityType,
      entityId: entityId ?? this.entityId,
    );
  }
}

class NotificationNotifier extends Notifier<List<AppNotification>> {
  bool _isLoading = false;

  @override
  List<AppNotification> build() {
    // Cleanly react to auth state transitions: clear and reload scoped notifications
    ref.listen(currentUserProvider, (previous, next) {
      final prevId = previous?.value?.id ?? previous?.value?.uid;
      final nextId = next.value?.id ?? next.value?.uid;
      if (prevId != nextId) {
        state = [];
        final empId = next.value?.employeeId ?? next.value?.uid;
        loadLiveNotifications(employeeId: empId, force: true);
      }
    });

    final currentUser = ref.read(currentUserProvider).value;
    final empId = currentUser?.employeeId ?? currentUser?.uid;
    Future.microtask(() => loadLiveNotifications(employeeId: empId));
    return [];
  }

  Future<String?> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('jwt_token');
  }

  Future<void> loadLiveNotifications({String? employeeId, bool force = false}) async {
    if (_isLoading && !force) return;
    _isLoading = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token');
      if (token == null || token.isEmpty) return;

      String? empId = employeeId;
      if (empId == null || empId.isEmpty) {
        final currentUser = ref.read(currentUserProvider).value;
        empId = currentUser?.employeeId ?? currentUser?.uid ?? prefs.getString('employee_id');
      }

      final queryParams = <String, String>{};
      if (empId != null && empId.isNotEmpty) {
        queryParams['employee_id'] = empId;
      }
      final uri = Uri.parse('${ApiConfig.baseUrl}/core/notifications')
          .replace(queryParameters: queryParams.isNotEmpty ? queryParams : null);

      final response = await http.get(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        final liveList = data.map((item) {
          final id = item['id'].toString();
          final title = item['title']?.toString() ?? 'Notification';
          final message = item['message']?.toString() ?? '';
          final type = item['type']?.toString().toUpperCase() ?? 'SYSTEM';
          final isRead = item['is_read'] == true;
          final createdAtStr = item['created_at']?.toString();
          DateTime? dt = createdAtStr != null ? DateTime.tryParse(createdAtStr) : null;
          String timeStr = 'Just now';
          if (dt != null) {
            final diff = DateTime.now().difference(dt);
            if (diff.inMinutes < 1) {
              timeStr = 'Just now';
            } else if (diff.inMinutes < 60) {
              timeStr = '${diff.inMinutes}m ago';
            } else if (diff.inHours < 24) {
              timeStr = '${diff.inHours}h ago';
            } else {
              timeStr = DateFormat('MMM d, h:mm a').format(dt);
            }
          }

          IconData icon = LucideIcons.bell;
          String category = 'System';
          if (type == 'TASK') {
            icon = LucideIcons.checkSquare;
            category = 'Tasks';
          } else if (type == 'LEAD') {
            icon = LucideIcons.userPlus;
            category = 'Leads';
          } else if (type == 'PROJECT') {
            icon = LucideIcons.folderKanban;
            category = 'Projects';
          } else if (type == 'LEAVE') {
            icon = LucideIcons.calendarOff;
            category = 'Leave';
          } else if (type == 'ATTENDANCE') {
            icon = LucideIcons.clock;
            category = 'Attendance';
          } else if (type == 'CHAT' || type == 'MENTION' || type == 'MESSAGE') {
            icon = LucideIcons.messagesSquare;
            category = 'Messages';
          }

          return AppNotification(
            id: id,
            title: title,
            message: message,
            time: timeStr,
            icon: icon,
            category: category,
            isRead: isRead,
            entityType: item['entity_type']?.toString(),
            entityId: item['entity_id']?.toString(),
          );
        }).toList();

        state = liveList;
      }
    } catch (e) {
      debugPrint('Error loading live notifications: $e');
    } finally {
      _isLoading = false;
    }
  }

  void addNotification(AppNotification notification) {
    state = [notification, ...state];
  }

  Future<void> markAllRead() async {
    state = state.map((n) => n.copyWith(isRead: true)).toList();
    try {
      final token = await _getToken();
      if (token == null || token.isEmpty) return;

      final uri = Uri.parse('${ApiConfig.baseUrl}/core/notifications/read-all');
      await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
    } catch (e) {
      debugPrint('Error marking all notifications as read: $e');
    }
  }

  Future<void> markAsRead(String id) async {
    final index = state.indexWhere((n) => n.id == id);
    if (index != -1 && state[index].isRead) return;

    state = state
        .map((n) => n.id == id ? n.copyWith(isRead: true) : n)
        .toList();

    try {
      final token = await _getToken();
      if (token == null || token.isEmpty) return;

      final uri = Uri.parse('${ApiConfig.baseUrl}/core/notifications/$id/read');
      await http.patch(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
    } catch (e) {
      debugPrint('Error marking notification $id as read: $e');
    }
  }

  Future<void> markAsUnread(String id) async {
    state = state
        .map((n) => n.id == id ? n.copyWith(isRead: false) : n)
        .toList();

    try {
      final token = await _getToken();
      if (token == null || token.isEmpty) return;

      final uri = Uri.parse('${ApiConfig.baseUrl}/core/notifications/$id/unread');
      await http.patch(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
    } catch (e) {
      debugPrint('Error marking notification $id as unread: $e');
    }
  }

  Future<void> deleteNotification(String id) async {
    state = state.where((n) => n.id != id).toList();

    try {
      final token = await _getToken();
      if (token == null || token.isEmpty) return;

      final uri = Uri.parse('${ApiConfig.baseUrl}/core/notifications/$id');
      await http.delete(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
    } catch (e) {
      debugPrint('Error deleting notification $id: $e');
    }
  }

  void insertNotification(int index, AppNotification notification) {
    final newState = List<AppNotification>.from(state);
    newState.insert(index, notification);
    state = newState;
  }

  Future<void> clearSidebarNotifications() async {
    state = state
        .map((n) => n.copyWith(isRead: true, isClearedFromSidebar: true))
        .toList();
    await markAllRead();
  }

  Future<void> clearAll() async {
    state = [];

    try {
      final token = await _getToken();
      if (token == null || token.isEmpty) return;

      final uri = Uri.parse('${ApiConfig.baseUrl}/core/notifications');
      await http.delete(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
    } catch (e) {
      debugPrint('Error clearing all notifications: $e');
    }
  }

  int get unreadCount => state.where((n) => !n.isRead).length;
}

final notificationProvider =
    NotifierProvider<NotificationNotifier, List<AppNotification>>(() {
      return NotificationNotifier();
    });
