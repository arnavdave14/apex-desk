import '../models/project_task_model.dart';
import '../models/project_status.dart';

class ProjectMemberModel {
  final int id;
  final int projectId;
  final String employeeId;
  final String employeeName;
  final String role;
  final DateTime createdAt;

  ProjectMemberModel({
    required this.id,
    required this.projectId,
    required this.employeeId,
    required this.employeeName,
    this.role = 'Member',
    required this.createdAt,
  });

  factory ProjectMemberModel.fromJson(Map<String, dynamic> json) {
    return ProjectMemberModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      projectId: (json['project_id'] as num?)?.toInt() ?? 0,
      employeeId: json['employee_id']?.toString() ?? '',
      employeeName: json['employee_name']?.toString() ?? '',
      role: json['role']?.toString() ?? 'Member',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class ProjectActivityModel {
  final int id;
  final int projectId;
  final String action;
  final String performedBy;
  final String? metaData;
  final DateTime createdAt;

  ProjectActivityModel({
    required this.id,
    required this.projectId,
    required this.action,
    required this.performedBy,
    this.metaData,
    required this.createdAt,
  });

  factory ProjectActivityModel.fromJson(Map<String, dynamic> json) {
    return ProjectActivityModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      projectId: (json['project_id'] as num?)?.toInt() ?? 0,
      action: json['action']?.toString() ?? '',
      performedBy: json['performed_by']?.toString() ?? 'Admin',
      metaData: json['meta_data']?.toString(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class ProjectModel {
  final String id;
  final String projectName;
  final String clientName;
  final String companyName;
  final String? managerId;
  final String manager;
  final String? leadId;
  final String? quotationId;
  final double budget;
  final DateTime startDate;
  final DateTime deadline;
  final String _dbStatus; // stored raw status
  final String priority; // 'Low', 'Medium', 'High', 'Urgent'
  final String description;
  final double progress; // 0.0 to 100.0 (authoritative from backend)
  final String projectType; // 'PROJECT', 'CHANNEL', 'DM'
  final int? linkedProjectId;
  final DateTime? archivedAt;
  final List<String> teamMembers;
  final int memberCount;
  final int totalTasks;
  final int completedTasks;
  final DateTime createdAt;
  final DateTime? updatedAt;

  // Lazily loaded for detail view
  final List<ProjectTask> tasks;
  final List<ProjectMemberModel> members;
  final List<ProjectActivityModel> activityLogs;

  ProjectModel({
    required this.id,
    required this.projectName,
    required this.clientName,
    required this.companyName,
    this.managerId,
    required this.manager,
    this.leadId,
    this.quotationId,
    required this.budget,
    required this.startDate,
    required this.deadline,
    required String status,
    this.priority = 'Medium',
    required this.description,
    this.progress = 0.0,
    this.projectType = 'PROJECT',
    this.linkedProjectId,
    this.archivedAt,
    this.teamMembers = const [],
    this.memberCount = 0,
    this.totalTasks = 0,
    this.completedTasks = 0,
    required this.createdAt,
    this.updatedAt,
    this.tasks = const [],
    this.members = const [],
    this.activityLogs = const [],
  }) : _dbStatus = status;


  bool get isArchived => archivedAt != null;

  /// Whether this is a real business project (not a chat channel or DM)
  bool get isRealProject =>
      (projectType.toUpperCase() == 'PROJECT') &&
      !projectName.startsWith('DM:') &&
      !projectName.startsWith('#');

  /// Whether this is a chat channel / group
  bool get isChannel =>
      projectType.toUpperCase() == 'CHANNEL' || projectName.startsWith('#');

  /// Whether this is a 1-on-1 direct message
  bool get isDirectMessage =>
      projectType.toUpperCase() == 'DM' || projectName.startsWith('DM:');

  /// Alias for projectName
  String get name => projectName;

  /// Robust numeric ID resolution for project chat and foreign keys
  int get numericId {
    final direct = int.tryParse(id.trim());
    if (direct != null && direct > 0) return direct;
    final digits = id.replaceAll(RegExp(r'[^0-9]'), '');
    final extracted = int.tryParse(digits);
    if (extracted != null && extracted > 0) return extracted;
    return (id.hashCode.abs() % 9000) + 1;
  }


  ProjectStatus get canonicalStatus => ProjectStatus.fromString(status, isArchived: isArchived);

  String get status {
    if (isArchived) return 'Archived';
    if (totalTasks == 0 && tasks.isEmpty) {
      if (_dbStatus.isNotEmpty && _dbStatus.toLowerCase() != 'pending') {
        return ProjectStatus.fromString(_dbStatus).label;
      }
      return ProjectStatus.pending.label;
    }
    
    if (tasks.isNotEmpty) {
      bool allPending = true;
      bool allCompleted = true;
      for (final t in tasks) {
        final st = t.status.toLowerCase();
        final isDone = st == 'completed' || st == 'done' || st == 'approved' || t.isCompleted;
        final isPending = st == 'pending' || st == 'todo' || st == 'to do';
        
        if (!isPending) allPending = false;
        if (!isDone) allCompleted = false;
      }
      
      if (allPending) return ProjectStatus.pending.label;
      if (allCompleted) return ProjectStatus.completed.label;
      return ProjectStatus.inProgress.label;
    }

    if (totalTasks > 0) {
      if (completedTasks == totalTasks) return ProjectStatus.completed.label;
      if (completedTasks > 0) return ProjectStatus.inProgress.label;
    }

    return ProjectStatus.fromString(_dbStatus).label;
  }

  ProjectHealth get health => ProjectHealth.calculate(
    deadline: deadline,
    startDate: startDate,
    progress: calculatedProgress,
    totalTasks: totalTasks > 0 ? totalTasks : tasks.length,
    completedTasks: completedTasks > 0 ? completedTasks : tasks.where((t) => t.isCompleted).length,
    status: status,
  );

  double get calculatedProgress {
    if (status.toLowerCase() == 'done' || status.toLowerCase() == 'completed') {
      return 100.0;
    }
    if (tasks.isNotEmpty) {
      int doneCount = 0;
      for (final t in tasks) {
        final st = t.status.toLowerCase();
        if (st == 'completed' || st == 'done' || st == 'approved' || t.isCompleted) {
          doneCount++;
        }
      }
      return ((doneCount / tasks.length) * 100.0).clamp(0.0, 100.0);
    }
    if (totalTasks > 0) {
      return ((completedTasks / totalTasks) * 100.0).clamp(0.0, 100.0);
    }
    if (totalTasks > 0 && completedTasks > 0) {
      return ((completedTasks / totalTasks) * 100.0).clamp(0.0, 100.0);
    }
    if (progress > 0) {
      return progress;
    }
    if (status.toLowerCase() == 'running' || status.toLowerCase() == 'in progress') {
      final totalDays = deadline.difference(startDate).inDays;
      if (totalDays > 0) {
        final elapsed = DateTime.now().difference(startDate).inDays;
        final pct = (elapsed / totalDays) * 100.0;
        return pct.clamp(20.0, 85.0);
      }
      return 50.0;
    }
    return 0.0;
  }

  /// Progress normalized as a fraction between 0.0 and 1.0 (clamped for LinearProgressIndicator)
  double get progressFraction => (calculatedProgress / 100.0).clamp(0.0, 1.0);

  /// Alias for progressFraction (0.0 to 1.0)
  double get progressPercent => progressFraction;

  int get daysRemaining {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(deadline.year, deadline.month, deadline.day);
    return due.difference(today).inDays;
  }

  bool get isOverdue {
    if (status == 'Done' || status == 'Completed' || canonicalStatus == ProjectStatus.completed) return false;
    return daysRemaining < 0;
  }

  String get deadlineLabel {
    if (status == 'Done' || status == 'Completed') {
      return 'Completed';
    }
    final days = daysRemaining;
    if (days < 0) {
      return 'Overdue';
    } else if (days == 0) {
      return 'Due Today';
    } else if (days == 1) {
      return '1 day left';
    } else {
      return '$days days left';
    }
  }

  factory ProjectModel.fromApi(Map<String, dynamic> data) {
    DateTime? parseD(dynamic v) {
      if (v == null) return null;
      if (v is DateTime) return v;
      return DateTime.tryParse(v.toString());
    }

    final pId = data['id']?.toString() ?? '';
    final name = data['name']?.toString() ?? data['projectName']?.toString() ?? '';
    final client = data['client_name']?.toString() ?? data['clientName']?.toString() ?? '';
    final company = data['company_name']?.toString() ?? data['companyName']?.toString() ?? '';
    final mgrId = data['manager_id']?.toString();
    final mgrName = data['manager_name']?.toString() ?? data['manager']?.toString() ?? '';
    final lId = data['lead_id']?.toString() ?? data['leadId']?.toString();
    final qId = data['quotation_id']?.toString() ?? data['quotationId']?.toString();
    final b = (data['budget'] as num?)?.toDouble() ?? 0.0;
    final dead = parseD(data['deadline']) ?? DateTime.now().add(const Duration(days: 30));
    final stat = data['status']?.toString() ?? 'Pending';
    final prio = data['priority']?.toString() ?? 'Medium';
    final desc = data['description']?.toString() ?? '';
    final prog = (data['progress'] as num?)?.toDouble() ?? 0.0;
    final pType = data['project_type']?.toString() ??
        (name.startsWith('DM:') ? 'DM' : (name.startsWith('#') ? 'CHANNEL' : 'PROJECT'));
    final linkedPId = (data['linked_project_id'] as num?)?.toInt();
    final arch = parseD(data['archived_at']);
    final created = parseD(data['created_at']) ?? parseD(data['createdAt']) ?? DateTime.now();
    final updated = parseD(data['updated_at']);

    final mCount = (data['member_count'] as num?)?.toInt() ?? 0;
    final tTasks = (data['total_tasks'] as num?)?.toInt() ?? 0;
    final cTasks = (data['completed_tasks'] as num?)?.toInt() ?? 0;

    List<ProjectTask> taskList = [];
    if (data['tasks'] is List) {
      taskList = (data['tasks'] as List).map((t) => ProjectTask.fromMap(t, t['id'].toString())).toList();
    }

    List<ProjectMemberModel> memberList = [];
    if (data['members'] is List) {
      memberList = (data['members'] as List).map((m) => ProjectMemberModel.fromJson(m)).toList();
    }

    List<ProjectActivityModel> logList = [];
    if (data['activity_logs'] is List) {
      logList = (data['activity_logs'] as List).map((a) => ProjectActivityModel.fromJson(a)).toList();
    }

    return ProjectModel(
      id: pId,
      projectName: name,
      clientName: client,
      companyName: company,
      managerId: mgrId,
      manager: mgrName,
      leadId: lId,
      quotationId: qId,
      budget: b,
      startDate: created,
      deadline: dead,
      status: stat,
      priority: prio,
      description: desc,
      progress: prog,
      projectType: pType,
      linkedProjectId: linkedPId,
      archivedAt: arch,
      memberCount: mCount > 0 ? mCount : memberList.length,
      totalTasks: tTasks > 0 ? tTasks : taskList.length,
      completedTasks: cTasks,
      createdAt: created,
      updatedAt: updated,
      tasks: taskList,
      members: memberList,
      activityLogs: logList,
      teamMembers: memberList.map((m) => m.employeeName).toList(),
    );
  }

  // Backward compatibility alias
  factory ProjectModel.fromMap(Map<String, dynamic> data, String documentId) {
    return ProjectModel.fromApi({...data, 'id': documentId});
  }

  Map<String, dynamic> toCreateJson() {
    return {
      'name': projectName,
      'client_name': clientName,
      'company_name': companyName,
      'manager_id': managerId,
      'manager_name': manager,
      'lead_id': leadId,
      'quotation_id': quotationId,
      'budget': budget,
      'deadline': deadline.toIso8601String(),
      'status': status,
      'priority': priority,
      'description': description,
      'progress': progress,
      'project_type': projectType,
      'linked_project_id': linkedProjectId,
      if (teamMembers.isNotEmpty) 'team_members': teamMembers,
    };
  }

  Map<String, dynamic> toUpdateJson() {
    return {
      'name': projectName,
      'client_name': clientName,
      'company_name': companyName,
      'manager_id': managerId,
      'manager_name': manager,
      'lead_id': leadId,
      'quotation_id': quotationId,
      'budget': budget,
      'deadline': deadline.toIso8601String(),
      'status': status,
      'priority': priority,
      'description': description,
      'project_type': projectType,
      'linked_project_id': linkedProjectId,
      if (teamMembers.isNotEmpty) 'team_members': teamMembers,
    };
  }

  ProjectModel copyWith({
    String? id,
    String? projectName,
    String? clientName,
    String? companyName,
    String? managerId,
    String? manager,
    String? leadId,
    String? quotationId,
    double? budget,
    DateTime? startDate,
    DateTime? deadline,
    String? status,
    String? priority,
    String? description,
    double? progress,
    String? projectType,
    int? linkedProjectId,
    DateTime? archivedAt,
    List<String>? teamMembers,
    int? memberCount,
    int? totalTasks,
    int? completedTasks,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<ProjectTask>? tasks,
    List<ProjectMemberModel>? members,
    List<ProjectActivityModel>? activityLogs,
  }) {
    return ProjectModel(
      id: id ?? this.id,
      projectName: projectName ?? this.projectName,
      clientName: clientName ?? this.clientName,
      companyName: companyName ?? this.companyName,
      managerId: managerId ?? this.managerId,
      manager: manager ?? this.manager,
      leadId: leadId ?? this.leadId,
      quotationId: quotationId ?? this.quotationId,
      budget: budget ?? this.budget,
      startDate: startDate ?? this.startDate,
      deadline: deadline ?? this.deadline,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      description: description ?? this.description,
      progress: progress ?? this.progress,
      projectType: projectType ?? this.projectType,
      linkedProjectId: linkedProjectId ?? this.linkedProjectId,
      archivedAt: archivedAt ?? this.archivedAt,
      teamMembers: teamMembers ?? this.teamMembers,
      memberCount: memberCount ?? this.memberCount,
      totalTasks: totalTasks ?? this.totalTasks,
      completedTasks: completedTasks ?? this.completedTasks,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      tasks: tasks ?? this.tasks,
      members: members ?? this.members,
      activityLogs: activityLogs ?? this.activityLogs,
    );
  }
}
