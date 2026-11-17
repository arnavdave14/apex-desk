class TaskDailyUpdateModel {
  final int id;
  final int taskId;
  final String? taskTitle;
  final String employeeId;
  final String? employeeName;
  final DateTime updateDate;
  final String summary;
  final String? blockers;
  final double hoursSpent;
  final int progressPercent;
  final String? statusAfter;
  final DateTime? createdAt;

  const TaskDailyUpdateModel({
    required this.id,
    required this.taskId,
    this.taskTitle,
    required this.employeeId,
    this.employeeName,
    required this.updateDate,
    required this.summary,
    this.blockers,
    this.hoursSpent = 0.0,
    this.progressPercent = 0,
    this.statusAfter,
    this.createdAt,
  });

  factory TaskDailyUpdateModel.fromJson(Map<String, dynamic> json) {
    return TaskDailyUpdateModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      taskId: (json['task_id'] as num?)?.toInt() ?? 0,
      taskTitle: json['task_title']?.toString(),
      employeeId: (json['employee_id'] ?? '').toString(),
      employeeName: json['employee_name']?.toString(),
      updateDate: DateTime.tryParse((json['update_date'] ?? '').toString()) ?? DateTime.now(),
      summary: (json['summary'] ?? '').toString(),
      blockers: json['blockers']?.toString(),
      hoursSpent: (json['hours_spent'] as num?)?.toDouble() ?? 0.0,
      progressPercent: (json['progress_percent'] as num?)?.toInt() ?? 0,
      statusAfter: json['status_after']?.toString(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }
}

