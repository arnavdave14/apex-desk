import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';

import '../mock/demo_notifications.dart';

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
  @override
  List<AppNotification> build() {
    return DemoNotificationsData.getNotifications();
  }

  void addNotification(AppNotification notification) {
    state = [notification, ...state];
  }

  void markAllRead() {
    state = state.map((n) => n.copyWith(isRead: true)).toList();
  }

  void markAsRead(String id) {
    state = state
        .map((n) => n.id == id ? n.copyWith(isRead: true) : n)
        .toList();
  }

  void markAsUnread(String id) {
    state = state
        .map((n) => n.id == id ? n.copyWith(isRead: false) : n)
        .toList();
  }

  void deleteNotification(String id) {
    state = state.where((n) => n.id != id).toList();
  }

  void insertNotification(int index, AppNotification notification) {
    final newState = List<AppNotification>.from(state);
    newState.insert(index, notification);
    state = newState;
  }

  void clearSidebarNotifications() {
    state = state
        .map((n) => n.copyWith(isRead: true, isClearedFromSidebar: true))
        .toList();
  }

  void clearAll() {
    state = [];
  }

  int get unreadCount => state.where((n) => !n.isRead).length;
}

final notificationProvider =
    NotifierProvider<NotificationNotifier, List<AppNotification>>(() {
      return NotificationNotifier();
    });
