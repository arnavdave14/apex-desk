import 'package:flutter/material.dart';

/// Canonical task model for Office Management System.
/// Used by TaskRepository, TodayTasksProvider, and every UI widget.
/// No widget accesses SQLite directly — all data flows through this model.
class TodayTask {
  // ── Identity ────────────────────────────────────────────────────────────────
  final String id;

  // ── Core Fields ─────────────────────────────────────────────────────────────
  final String title;
  final String description;

  // ── Classification ───────────────────────────────────────────────────────────
  /// 'High' | 'Medium' | 'Low'
  final String priority;

  /// 'Pending' | 'In Progress' | 'Completed'
  final String status;

  /// 'Personal' | 'Employee'
  final String taskType;

  /// 'General' | 'HR' | 'Project' | 'Lead' | 'Finance' | 'Meeting'
  final String category;

  // ── Assignment ───────────────────────────────────────────────────────────────
  /// Employee DB id, or '' when Personal
  final String assignedEmployeeId;

  /// Employee display name, or '' when Personal
  final String assignedEmployeeName;

  /// Who created this task
  final String createdBy;

  // ── Scheduling ───────────────────────────────────────────────────────────────
  /// Full DateTime used for sorting and overdue checks
  final DateTime? dueDate;

  /// Display-only time string 'HH:mm', derived or explicit
  final String? dueTime;

  // ── Timestamps ───────────────────────────────────────────────────────────────
  final DateTime createdAt;
  final DateTime updatedAt;

  const TodayTask({
    required this.id,
    required this.title,
    this.description = '',
    this.priority = 'Medium',
    this.status = 'Pending',
    this.taskType = 'Personal',
    this.category = 'General',
    this.assignedEmployeeId = '',
    this.assignedEmployeeName = '',
    this.createdBy = 'Admin',
    this.dueDate,
    this.dueTime,
    required this.createdAt,
    required this.updatedAt,
  });

  // ── Deserialization ──────────────────────────────────────────────────────────
  factory TodayTask.fromMap(Map<String, dynamic> map) {
    // Handle legacy 'assignedTo'/'assignedToName' columns
    final rawAssignedTo = (map['assignedTo'] as String? ?? '');
    final storedTaskType = map['taskType'] as String? ?? '';

    // Derive taskType from stored value or legacy assignedTo
    String taskType;
    if (storedTaskType.isNotEmpty) {
      taskType = storedTaskType;
    } else {
      taskType = (rawAssignedTo.isEmpty || rawAssignedTo == 'personal')
          ? 'Personal'
          : 'Employee';
    }

    // Normalise assignedEmployeeId
    final assignedEmployeeId =
        (rawAssignedTo == 'personal' || rawAssignedTo.isEmpty)
        ? ''
        : rawAssignedTo;

    // Parse dueDate
    final dueDateStr = map['dueDate'] as String?;
    DateTime? dueDate = dueDateStr != null
        ? DateTime.tryParse(dueDateStr)
        : null;

    // Build dueTime from explicit column or extract from dueDate
    String? dueTime = map['dueTime'] as String?;
    if ((dueTime == null || dueTime.isEmpty) && dueDate != null) {
      if (dueDate.hour != 0 || dueDate.minute != 0) {
        dueTime =
            '${dueDate.hour.toString().padLeft(2, '0')}:${dueDate.minute.toString().padLeft(2, '0')}';
      }
    }

    return TodayTask(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      description: map['description'] as String? ?? '',
      priority: map['priority'] as String? ?? 'Medium',
      status: map['status'] as String? ?? 'Pending',
      taskType: taskType,
      category: map['category'] as String? ?? 'General',
      assignedEmployeeId: assignedEmployeeId,
      assignedEmployeeName: map['assignedToName'] as String? ?? '',
      createdBy: map['createdBy'] as String? ?? 'Admin',
      dueDate: dueDate,
      dueTime: dueTime,
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt'] as String) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: map['updatedAt'] != null
          ? DateTime.tryParse(map['updatedAt'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  // ── Serialization ────────────────────────────────────────────────────────────
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'priority': priority,
      'status': status,
      'taskType': taskType,
      'category': category,
      // Store in legacy columns for backward compat
      'assignedTo': taskType == 'Personal' ? 'personal' : assignedEmployeeId,
      'assignedToName': assignedEmployeeName,
      'createdBy': createdBy,
      'dueDate': dueDate?.toIso8601String(),
      'dueTime': dueTime,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  // ── Copy ──────────────────────────────────────────────────────────────────────
  TodayTask copyWith({
    String? id,
    String? title,
    String? description,
    String? priority,
    String? status,
    String? taskType,
    String? category,
    String? assignedEmployeeId,
    String? assignedEmployeeName,
    String? createdBy,
    DateTime? dueDate,
    bool clearDueDate = false,
    String? dueTime,
    bool clearDueTime = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return TodayTask(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      taskType: taskType ?? this.taskType,
      category: category ?? this.category,
      assignedEmployeeId: assignedEmployeeId ?? this.assignedEmployeeId,
      assignedEmployeeName: assignedEmployeeName ?? this.assignedEmployeeName,
      createdBy: createdBy ?? this.createdBy,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      dueTime: clearDueTime ? null : (dueTime ?? this.dueTime),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // ── Computed Helpers ─────────────────────────────────────────────────────────
  bool get isPersonal => taskType == 'Personal';
  bool get isEmployee => taskType == 'Employee';
  bool get isCompleted => status == 'Completed';
  bool get isInProgress => status == 'In Progress';
  bool get isPending => status == 'Pending';
  bool get isActive => !isCompleted;

  bool get isOverdue {
    if (isCompleted) return false;
    if (dueDate == null) return false;
    return dueDate!.isBefore(DateTime.now());
  }

  bool get isDueToday {
    if (dueDate == null) return false;
    final now = DateTime.now();
    return dueDate!.year == now.year &&
        dueDate!.month == now.month &&
        dueDate!.day == now.day;
  }

  /// Combined dueDate+dueTime as a single DateTime for display
  DateTime? get dueDatetime {
    if (dueDate == null) return null;
    if (dueTime == null) return dueDate;
    final parts = dueTime!.split(':');
    if (parts.length != 2) return dueDate;
    return DateTime(
      dueDate!.year,
      dueDate!.month,
      dueDate!.day,
      int.tryParse(parts[0]) ?? 0,
      int.tryParse(parts[1]) ?? 0,
    );
  }

  // ── UI Colour Helpers ─────────────────────────────────────────────────────────
  Color get statusColor {
    switch (status) {
      case 'Completed':
        return const Color(0xFF10B981);
      case 'In Progress':
        return const Color(0xFF6366F1);
      default:
        return const Color(0xFFF59E0B);
    }
  }

  Color get priorityColor {
    switch (priority) {
      case 'High':
        return const Color(0xFFEF4444);
      case 'Low':
        return const Color(0xFF10B981);
      default:
        return const Color(0xFFF59E0B);
    }
  }

  // ── Static Helpers ────────────────────────────────────────────────────────────
  static const List<String> priorities = ['High', 'Medium', 'Low'];
  static const List<String> statuses = ['Pending', 'In Progress', 'Completed'];
  static const List<String> taskTypes = ['Personal', 'Employee'];
  static const List<String> categories = [
    'General',
    'HR',
    'Project',
    'Lead',
    'Finance',
    'Meeting',
  ];

  static Color priorityColorFor(String p) {
    switch (p) {
      case 'High':
        return const Color(0xFFEF4444);
      case 'Low':
        return const Color(0xFF10B981);
      default:
        return const Color(0xFFF59E0B);
    }
  }

  static Color statusColorFor(String s) {
    switch (s) {
      case 'Completed':
        return const Color(0xFF10B981);
      case 'In Progress':
        return const Color(0xFF6366F1);
      default:
        return const Color(0xFFF59E0B);
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is TodayTask && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
