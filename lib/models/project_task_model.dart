class ProjectTask {
  final String id;
  final String projectId;
  final String title;
  final String description;
  final String assignedTo;
  final String? assignedEmployeeName;
  final String status; // 'Pending', 'Running', 'Done'
  final String priority; // 'Low', 'Medium', 'High', 'Urgent'
  final String? githubLink;
  final String? rejectionReason;
  final DateTime createdAt;
  final DateTime? dueDate;
  final DateTime? updatedAt;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final int progressPercent;
  final int daysTaken;
  final int updatesCount;

  const ProjectTask({
    required this.id,
    required this.projectId,
    required this.title,
    required this.description,
    required this.assignedTo,
    this.assignedEmployeeName,
    this.status = 'Pending',
    this.priority = 'Medium',
    this.githubLink,
    this.rejectionReason,
    required this.createdAt,
    this.dueDate,
    this.updatedAt,
    this.startedAt,
    this.completedAt,
    this.progressPercent = 0,
    this.daysTaken = 0,
    this.updatesCount = 0,
  });

  bool get isCompleted => status.toLowerCase() == 'done' || status.toLowerCase() == 'completed';

  static DateTime? _parseDate(dynamic val) {
    if (val == null) return null;
    if (val is DateTime) return val;
    if (val is String) return DateTime.tryParse(val);
    return null;
  }

  factory ProjectTask.fromMap(Map<String, dynamic> data, String id) {
    return ProjectTask(
      id: id,
      projectId: (data['project_id'] ?? data['projectId'] ?? '').toString(),
      title: data['title']?.toString() ?? data['task_name']?.toString() ?? '',
      description: data['description']?.toString() ?? '',
      assignedTo: data['assigned_to']?.toString() ?? data['assignedTo']?.toString() ?? '',
      assignedEmployeeName: data['assigned_employee_name']?.toString() ?? data['assignedEmployeeName']?.toString(),
      status: data['status']?.toString() ?? 'Pending',
      priority: data['priority']?.toString() ?? 'Medium',
      githubLink: data['github_link']?.toString() ?? data['githubLink']?.toString(),
      rejectionReason: data['rejection_reason']?.toString() ?? data['rejectionReason']?.toString(),
      createdAt: _parseDate(data['created_at']) ?? _parseDate(data['createdAt']) ?? DateTime.now(),
      dueDate: _parseDate(data['due_date']) ?? _parseDate(data['dueDate']),
      updatedAt: _parseDate(data['updated_at']) ?? _parseDate(data['updatedAt']),
      startedAt: _parseDate(data['started_at']) ?? _parseDate(data['startedAt']),
      completedAt: _parseDate(data['completed_at']) ?? _parseDate(data['completedAt']),
      progressPercent: (data['progress_percent'] as num?)?.toInt() ?? 0,
      daysTaken: (data['days_taken'] as num?)?.toInt() ?? 0,
      updatesCount: (data['updates_count'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toCreateJson() {
    return {
      'title': title,
      'description': description,
      'status': status,
      'priority': priority,
      'project_id': int.tryParse(projectId),
      'assigned_to': assignedTo,
      'assigned_employee_name': assignedEmployeeName,
      'due_date': dueDate?.toIso8601String(),
    };
  }

  Map<String, dynamic> toUpdateJson() {
    return {
      'title': title,
      'description': description,
      'status': status,
      'priority': priority,
      'assigned_to': assignedTo,
      'assigned_employee_name': assignedEmployeeName,
      'due_date': dueDate?.toIso8601String(),
      if (githubLink != null) 'github_link': githubLink,
      if (rejectionReason != null) 'rejection_reason': rejectionReason,
    };
  }

  ProjectTask copyWith({
    String? id,
    String? projectId,
    String? title,
    String? description,
    String? assignedTo,
    String? assignedEmployeeName,
    String? status,
    String? priority,
    String? githubLink,
    String? rejectionReason,
    DateTime? createdAt,
    DateTime? dueDate,
    DateTime? updatedAt,
  }) {
    return ProjectTask(
      id: id ?? this.id,
      projectId: projectId ?? this.projectId,
      title: title ?? this.title,
      description: description ?? this.description,
      assignedTo: assignedTo ?? this.assignedTo,
      assignedEmployeeName: assignedEmployeeName ?? this.assignedEmployeeName,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      githubLink: githubLink ?? this.githubLink,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      createdAt: createdAt ?? this.createdAt,
      dueDate: dueDate ?? this.dueDate,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
