import 'package:flutter/material.dart';

/// Canonical task model for ApexDesk / Office Management System.
/// Used by TaskRepository, TodayTasksProvider, and all task UI widgets.
/// Directly maps to backend SQLAlchemy Task model and REST API schemas.
class TodayTask {
  // ── Identity ────────────────────────────────────────────────────────────────
  /// Backend integer ID auto-incremented by PostgreSQL/SQLite.
  final int id;

  // ── Core Fields ─────────────────────────────────────────────────────────────
  final String title;
  final String description;

  // ── Classification ───────────────────────────────────────────────────────────
  /// 'High' | 'Medium' | 'Low' | 'Urgent'
  final String priority;

  /// 'Pending' | 'In Progress' | 'Completed' | 'Done'
  final String status;

  /// 'Personal' | 'Employee'
  final String taskType;

  /// 'General' | 'HR' | 'Project' | 'Lead' | 'Finance' | 'Meeting'
  final String category;

  // ── Project Association ─────────────────────────────────────────────────────
  final int? projectId;

  // ── Assignment & Ownership ──────────────────────────────────────────────────
  /// Target employee ID (e.g. 'emp01') or null when personal
  final String? assignedTo;

  /// Display name of the assigned employee (empty string when personal/unspecified)
  final String assignedEmployeeName;

  /// Authenticated user ID of the creator (e.g. 'emp01' or 'admin01')
  final String? createdBy;

  // ── Scheduling & Daily Semantics ────────────────────────────────────────────
  /// Calendar date of intended work (YYYY-MM-DD)
  final DateTime? taskDate;

  /// Deadline timestamp
  final DateTime? dueDate;

  /// Display-only time string 'HH:mm'
  final String? dueTime;

  // ── Lifecycle & Audit Timestamps ────────────────────────────────────────────
  /// Timestamp of latest delegation event (null for personal tasks)
  final DateTime? assignedAt;

  /// Timestamp of latest completion event (cleared to null when reopened)
  final DateTime? completedAt;

  /// Soft-delete indicator
  final bool isDeleted;

  final DateTime createdAt;
  final DateTime updatedAt;

  TodayTask({
    required this.id,
    required this.title,
    this.description = '',
    this.priority = 'Medium',
    this.status = 'Pending',
    this.taskType = 'Personal',
    this.category = 'General',
    this.projectId,
    String? assignedTo,
    String? assignedEmployeeId,
    this.assignedEmployeeName = '',
    this.createdBy,
    this.taskDate,
    this.dueDate,
    this.dueTime,
    this.assignedAt,
    this.completedAt,
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  }) : assignedTo = assignedTo ?? (assignedEmployeeId?.isNotEmpty == true ? assignedEmployeeId : null);

  // ── Backward Compatibility Field ────────────────────────────────────────────
  String get assignedEmployeeId => assignedTo ?? '';
  String get stringId => id.toString();

  // ── Deserialization ──────────────────────────────────────────────────────────
  factory TodayTask.fromJson(Map<String, dynamic> json) => TodayTask.fromMap(json);

  factory TodayTask.fromMap(Map<String, dynamic> map) {
    // 1. Safe integer ID parsing
    final rawId = map['id'];
    final int id = rawId is int
        ? rawId
        : (int.tryParse(rawId?.toString() ?? '') ?? 0);

    // 2. Project ID parsing
    final rawProjectId = map['project_id'] ?? map['projectId'];
    final int? projectId = rawProjectId is int
        ? rawProjectId
        : (int.tryParse(rawProjectId?.toString() ?? ''));

    // 3. Assignment & Identity
    final String? assignedTo = map['assigned_to']?.toString() ??
        map['assignedTo']?.toString();
    final String assignedEmployeeName = map['assigned_employee_name']?.toString() ??
        map['assignedEmployeeName']?.toString() ??
        map['assignedToName']?.toString() ??
        '';
    final String? createdBy = map['created_by']?.toString() ??
        map['createdBy']?.toString();

    // 4. Date Parsing
    DateTime? parseDate(dynamic val) {
      if (val == null) return null;
      if (val is DateTime) return val.toLocal();
      if (val is String && val.isNotEmpty) {
        String s = val.trim();
        if (!s.endsWith('Z') &&
            !s.contains('+') &&
            !RegExp(r'-\d{2}:\d{2}$').hasMatch(s)) {
          s = '${s.replaceFirst(' ', 'T')}Z';
        }
        final d = DateTime.tryParse(s);
        return d?.toLocal();
      }
      return null;
    }

    final DateTime? taskDate = parseDate(map['task_date'] ?? map['taskDate']);
    final DateTime? dueDate = parseDate(map['due_date'] ?? map['dueDate']);
    final DateTime? assignedAt = parseDate(map['assigned_at'] ?? map['assignedAt']);
    final DateTime? completedAt = parseDate(map['completed_at'] ?? map['completedAt']);
    final DateTime createdAt = parseDate(map['created_at'] ?? map['createdAt']) ?? DateTime.now();
    final DateTime updatedAt = parseDate(map['updated_at'] ?? map['updatedAt']) ?? DateTime.now();

    // 5. TaskType
    final String storedTaskType = map['task_type']?.toString() ??
        map['taskType']?.toString() ??
        '';
    String taskType;
    if (storedTaskType.isNotEmpty) {
      taskType = storedTaskType;
    } else if (assignedAt == null &&
        (assignedTo == null ||
            assignedTo.isEmpty ||
            assignedTo == 'personal' ||
            (createdBy != null && createdBy.isNotEmpty && createdBy == assignedTo))) {
      taskType = 'Personal';
    } else {
      taskType = (assignedTo == null || assignedTo.isEmpty || assignedTo == 'personal')
          ? 'Personal'
          : 'Employee';
    }

    // 6. dueTime calculation
    String? dueTime = map['due_time']?.toString() ?? map['dueTime']?.toString();
    if ((dueTime == null || dueTime.isEmpty) && dueDate != null) {
      if (dueDate.hour != 0 || dueDate.minute != 0) {
        dueTime =
            '${dueDate.hour.toString().padLeft(2, '0')}:${dueDate.minute.toString().padLeft(2, '0')}';
      }
    }

    final bool isDeleted = map['is_deleted'] == true || map['isDeleted'] == true;

    return TodayTask(
      id: id,
      title: map['title']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      priority: map['priority']?.toString() ?? 'Medium',
      status: map['status']?.toString() ?? 'Pending',
      taskType: taskType,
      category: map['category']?.toString() ?? 'General',
      projectId: projectId,
      assignedTo: assignedTo,
      assignedEmployeeName: assignedEmployeeName,
      createdBy: createdBy,
      taskDate: taskDate,
      dueDate: dueDate,
      dueTime: dueTime,
      assignedAt: assignedAt,
      completedAt: completedAt,
      isDeleted: isDeleted,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  // ── Serialization ────────────────────────────────────────────────────────────
  Map<String, dynamic> toJson() => toMap();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'priority': priority,
      'status': status,
      'taskType': taskType,
      'category': category,
      'project_id': projectId,
      'assigned_to': assignedTo,
      'assigned_employee_name': assignedEmployeeName,
      'created_by': createdBy,
      'task_date': taskDate != null
          ? "${taskDate!.year.toString().padLeft(4, '0')}-${taskDate!.month.toString().padLeft(2, '0')}-${taskDate!.day.toString().padLeft(2, '0')}"
          : null,
      'due_date': dueDate?.toIso8601String(),
      'due_time': dueTime,
      'assigned_at': assignedAt?.toIso8601String(),
      'completed_at': completedAt?.toIso8601String(),
      'is_deleted': isDeleted,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      // Legacy alias keys for backward compatibility
      'assignedTo': assignedTo ?? '',
      'assignedToName': assignedEmployeeName,
      'assignedEmployeeId': assignedTo ?? '',
      'dueDate': dueDate?.toIso8601String(),
      'dueTime': dueTime,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  // ── CopyWith ──────────────────────────────────────────────────────────────────
  TodayTask copyWith({
    int? id,
    String? title,
    String? description,
    String? priority,
    String? status,
    String? taskType,
    String? category,
    int? projectId,
    bool clearProjectId = false,
    String? assignedTo,
    String? assignedEmployeeId,
    bool clearAssignedTo = false,
    String? assignedEmployeeName,
    bool clearAssignedEmployeeName = false,
    String? createdBy,
    DateTime? taskDate,
    bool clearTaskDate = false,
    DateTime? dueDate,
    bool clearDueDate = false,
    String? dueTime,
    bool clearDueTime = false,
    DateTime? assignedAt,
    bool clearAssignedAt = false,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    bool? isDeleted,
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
      projectId: clearProjectId ? null : (projectId ?? this.projectId),
      assignedTo: clearAssignedTo ? null : (assignedTo ?? assignedEmployeeId ?? this.assignedTo),
      assignedEmployeeName: clearAssignedEmployeeName
          ? ''
          : (assignedEmployeeName ?? this.assignedEmployeeName),
      createdBy: createdBy ?? this.createdBy,
      taskDate: clearTaskDate ? null : (taskDate ?? this.taskDate),
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      dueTime: clearDueTime ? null : (dueTime ?? this.dueTime),
      assignedAt: clearAssignedAt ? null : (assignedAt ?? this.assignedAt),
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // ── Task Source & Ownership Helpers ──────────────────────────────────────────
  /// True if task was personally created by the specified employee/user without Admin delegation.
  bool isSelfCreated(String? currentEmployeeId) {
    // If task was assigned through Admin assignment, it is an Admin-assigned task, NOT personal.
    if (assignedAt != null) return false;

    if (currentEmployeeId == null || currentEmployeeId.isEmpty) return false;
    if (createdBy != null && createdBy!.isNotEmpty) {
      return createdBy == currentEmployeeId &&
          (assignedTo == null || assignedTo!.isEmpty || assignedTo == currentEmployeeId);
    }
    // Fallback for legacy tasks without createdBy:
    return assignedTo == null ||
        assignedTo!.isEmpty ||
        assignedTo == currentEmployeeId ||
        taskType == 'Personal';
  }

  /// True if task is currently an Admin-assigned task for the specified employee.
  bool isAdminAssigned(String? currentEmployeeId) {
    if (currentEmployeeId == null || currentEmployeeId.isEmpty) return false;
    if (assignedAt != null) {
      if (assignedTo != null && assignedTo!.isNotEmpty) {
        return assignedTo == currentEmployeeId;
      }
      return createdBy != currentEmployeeId;
    }
    // Fallback if assignedAt is missing:
    if (createdBy != null && createdBy!.isNotEmpty) {
      return createdBy != currentEmployeeId && assignedTo == currentEmployeeId;
    }
    return false;
  }

  // ── Computed Status Helpers ──────────────────────────────────────────────────
  bool get isPersonalTask =>
      taskType == 'Personal' ||
      (assignedAt == null &&
          (assignedTo == null ||
              assignedTo!.isEmpty ||
              assignedTo == 'personal' ||
              (createdBy != null && createdBy!.isNotEmpty && createdBy == assignedTo)));
  bool get isPersonal => isPersonalTask;
  bool get isEmployee => !isPersonalTask;
  bool get isCompleted {
    final s = status.toLowerCase().trim();
    return s == 'completed' || s == 'done';
  }
  bool get isInProgress {
    final s = status.toLowerCase().replaceAll('_', ' ').trim();
    return s == 'in progress' || s == 'running' || s == 'review' || s == 'rework';
  }
  bool get isPending {
    final s = status.toLowerCase().trim();
    return s == 'pending' || s == 'todo' || s == 'to do';
  }
  bool get isActive => !isCompleted;

  bool get isOverdue {
    if (isCompleted) return false;
    if (dueDate == null) return false;
    final dt = dueDatetime;
    if (dt != null && dueTime != null && dueTime!.isNotEmpty) {
      return dt.isBefore(DateTime.now());
    }
    final endOfDueDay = DateTime(dueDate!.year, dueDate!.month, dueDate!.day, 23, 59, 59);
    return endOfDueDay.isBefore(DateTime.now());
  }

  bool isCarryOver(DateTime currentDate) {
    if (isCompleted) return false;
    if (taskDate == null) return false;
    final startOfCurrentDay = DateTime(currentDate.year, currentDate.month, currentDate.day);
    return taskDate!.isBefore(startOfCurrentDay);
  }

  bool get isDueToday {
    if (dueDate == null) return false;
    final now = DateTime.now();
    return dueDate!.year == now.year &&
        dueDate!.month == now.month &&
        dueDate!.day == now.day;
  }

  /// Combined dueDate + dueTime as a single DateTime for display & calendar sorting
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
    switch (status.toLowerCase()) {
      case 'completed':
      case 'done':
        return const Color(0xFF10B981);
      case 'in progress':
      case 'running':
        return const Color(0xFF6366F1);
      default:
        return const Color(0xFFF59E0B);
    }
  }

  Color get priorityColor {
    switch (priority.toLowerCase()) {
      case 'urgent':
      case 'high':
        return const Color(0xFFEF4444);
      case 'low':
        return const Color(0xFF10B981);
      default:
        return const Color(0xFFF59E0B);
    }
  }

  // ── Static Constants & Helpers ───────────────────────────────────────────────
  static const List<String> priorities = ['High', 'Medium', 'Low', 'Urgent'];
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
    switch (p.toLowerCase()) {
      case 'urgent':
      case 'high':
        return const Color(0xFFEF4444);
      case 'low':
        return const Color(0xFF10B981);
      default:
        return const Color(0xFFF59E0B);
    }
  }

  static Color statusColorFor(String s) {
    switch (s.toLowerCase()) {
      case 'completed':
      case 'done':
        return const Color(0xFF10B981);
      case 'in progress':
      case 'running':
        return const Color(0xFF6366F1);
      default:
        return const Color(0xFFF59E0B);
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is TodayTask && other.id == id);

  @override
  int get hashCode => id.hashCode;
}
