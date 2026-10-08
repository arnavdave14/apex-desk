import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/today_task_model.dart';
import '../services/api_config.dart';
import '../services/auth_service.dart';

// ═══════════════════════════════════════════════════════════════════════════════
//  Typed Exceptions
// ═══════════════════════════════════════════════════════════════════════════════

class TaskException implements Exception {
  final String message;
  final int? statusCode;
  const TaskException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class TaskAuthException extends TaskException {
  const TaskAuthException(super.message) : super(statusCode: 401);
}

class TaskPermissionException extends TaskException {
  const TaskPermissionException(super.message) : super(statusCode: 403);
}

class TaskNotFoundException extends TaskException {
  const TaskNotFoundException(super.message) : super(statusCode: 404);
}

class TaskServerException extends TaskException {
  const TaskServerException(super.message, {super.statusCode});
}

// ═══════════════════════════════════════════════════════════════════════════════
//  Task Repository (Single Source of Truth for Task REST Operations)
// ═══════════════════════════════════════════════════════════════════════════════

class TaskRepository {
  TaskRepository._internal();
  static final TaskRepository instance = TaskRepository._internal();

  Future<String?> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('jwt_token');
    if (token == null || token.isEmpty) {
      final authService = AuthService();
      await authService.autoAuthenticateDevSession();
      token = prefs.getString('jwt_token');
    }
    return token;
  }

  /// Helper to format calendar dates as 'YYYY-MM-DD'
  static String formatDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  /// Helper to extract clean error message from backend response body
  static String? _parseErrorMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded.containsKey('detail')) {
        return decoded['detail'].toString();
      }
    } catch (_) {}
    return null;
  }

  /// Fetches tasks from GET /core/tasks with optional date and employee filter.
  Future<List<TodayTask>> getAllTasks({DateTime? date, String? employeeId}) async {
    final token = await _getToken();
    if (token == null) throw const TaskAuthException('Authentication required to load tasks');

    final queryParams = <String, String>{};
    if (date != null) {
      queryParams['date'] = formatDate(date);
    }
    if (employeeId != null && employeeId.isNotEmpty) {
      queryParams['employee_id'] = employeeId;
    }

    final uri = Uri.parse('${ApiConfig.baseUrl}/core/tasks')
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
      return data
          .map((json) => TodayTask.fromJson(json as Map<String, dynamic>))
          .toList();
    } else if (response.statusCode == 401) {
      throw const TaskAuthException('Session expired or unauthorized');
    } else if (response.statusCode == 403) {
      final err = _parseErrorMessage(response.body) ??
          'Access forbidden: You do not have permission to view these tasks';
      throw TaskPermissionException(err);
    } else {
      final err = _parseErrorMessage(response.body) ??
          'Server error (${response.statusCode})';
      throw TaskServerException(err, statusCode: response.statusCode);
    }
  }

  /// Find task by integer or string ID
  Future<TodayTask?> getTaskById(dynamic id) async {
    final intId = id is int ? id : (int.tryParse(id.toString()) ?? 0);
    final tasks = await getAllTasks();
    try {
      return tasks.firstWhere((t) => t.id == intId);
    } catch (_) {
      return null;
    }
  }

  /// Inserts a new task via POST /core/tasks.
  Future<TodayTask> insertTask(TodayTask task) async {
    final token = await _getToken();
    if (token == null) throw const TaskAuthException('Authentication required');

    final payload = <String, dynamic>{
      'title': task.title,
      'description': task.description,
      'status': task.status,
      'priority': task.priority,
      if (task.projectId != null) 'project_id': task.projectId,
      if (task.assignedTo != null && task.assignedTo!.isNotEmpty)
        'assigned_to': task.assignedTo,
      if (task.assignedEmployeeName.isNotEmpty)
        'assigned_employee_name': task.assignedEmployeeName,
      if (task.taskDate != null) 'task_date': formatDate(task.taskDate!),
      if (task.dueDatetime != null)
        'due_date': task.dueDatetime!.toIso8601String(),
    };

    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/core/tasks'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode(payload),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      final data = jsonDecode(response.body);
      return TodayTask.fromJson(data as Map<String, dynamic>);
    } else if (response.statusCode == 403) {
      final err = _parseErrorMessage(response.body) ??
          'Employees can only create personal tasks for themselves';
      throw TaskPermissionException(err);
    } else if (response.statusCode == 401) {
      throw const TaskAuthException('Session expired or unauthorized');
    } else {
      final err = _parseErrorMessage(response.body) ??
          'Failed to create task (${response.statusCode})';
      throw TaskServerException(err, statusCode: response.statusCode);
    }
  }

  /// Updates task fields via PATCH /core/tasks/{id}.
  Future<TodayTask> updateTask(TodayTask task) async {
    final token = await _getToken();
    if (token == null) throw const TaskAuthException('Authentication required');

    final payload = <String, dynamic>{
      'title': task.title,
      'description': task.description,
      'status': task.status,
      'priority': task.priority,
      if (task.projectId != null) 'project_id': task.projectId,
      'assigned_to': task.assignedTo,
      'assigned_employee_name': task.assignedEmployeeName,
      if (task.taskDate != null) 'task_date': formatDate(task.taskDate!),
      if (task.dueDatetime != null)
        'due_date': task.dueDatetime!.toIso8601String(),
    };

    final response = await http.patch(
      Uri.parse('${ApiConfig.baseUrl}/core/tasks/${task.id}'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode(payload),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return TodayTask.fromJson(data as Map<String, dynamic>);
    } else if (response.statusCode == 403) {
      final err = _parseErrorMessage(response.body) ??
          'Access denied to update this task';
      throw TaskPermissionException(err);
    } else if (response.statusCode == 404) {
      throw TaskNotFoundException('Task #${task.id} not found');
    } else {
      final err = _parseErrorMessage(response.body) ??
          'Failed to update task (${response.statusCode})';
      throw TaskServerException(err, statusCode: response.statusCode);
    }
  }

  /// Updates status only via PATCH /core/tasks/{id}.
  Future<TodayTask> updateStatus(dynamic id, String newStatus) async {
    final token = await _getToken();
    if (token == null) throw const TaskAuthException('Authentication required');
    final intId = id is int ? id : (int.tryParse(id.toString()) ?? 0);

    final response = await http.patch(
      Uri.parse('${ApiConfig.baseUrl}/core/tasks/$intId'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'status': newStatus}),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return TodayTask.fromJson(data as Map<String, dynamic>);
    } else if (response.statusCode == 403) {
      final err = _parseErrorMessage(response.body) ??
          'Access denied to update this task';
      throw TaskPermissionException(err);
    } else if (response.statusCode == 404) {
      throw TaskNotFoundException('Task #$intId not found');
    } else {
      final err = _parseErrorMessage(response.body) ??
          'Failed to update status (${response.statusCode})';
      throw TaskServerException(err, statusCode: response.statusCode);
    }
  }

  /// Soft deletes a task via DELETE /core/tasks/{id}.
  Future<bool> deleteTask(dynamic id) async {
    final token = await _getToken();
    if (token == null) throw const TaskAuthException('Authentication required');
    final intId = id is int ? id : (int.tryParse(id.toString()) ?? 0);

    final response = await http.delete(
      Uri.parse('${ApiConfig.baseUrl}/core/tasks/$intId'),
      headers: {
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      return true;
    } else if (response.statusCode == 403) {
      final err = _parseErrorMessage(response.body) ??
          'Employees can only delete tasks personally created by them';
      throw TaskPermissionException(err);
    } else if (response.statusCode == 404) {
      throw TaskNotFoundException('Task #$intId not found');
    } else {
      final err = _parseErrorMessage(response.body) ??
          'Failed to delete task (${response.statusCode})';
      throw TaskServerException(err, statusCode: response.statusCode);
    }
  }

  /// Restores a soft-deleted task via POST /core/tasks/{id}/restore.
  Future<TodayTask> restoreTask(dynamic id) async {
    final token = await _getToken();
    if (token == null) throw const TaskAuthException('Authentication required');
    final intId = id is int ? id : (int.tryParse(id.toString()) ?? 0);

    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/core/tasks/$intId/restore'),
      headers: {
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return TodayTask.fromJson(data as Map<String, dynamic>);
    } else if (response.statusCode == 403) {
      final err = _parseErrorMessage(response.body) ??
          'Employees can only restore tasks personally created by them';
      throw TaskPermissionException(err);
    } else if (response.statusCode == 404) {
      throw TaskNotFoundException('Task #$intId not found');
    } else {
      final err = _parseErrorMessage(response.body) ??
          'Failed to restore task (${response.statusCode})';
      throw TaskServerException(err, statusCode: response.statusCode);
    }
  }

  /// Duplicates an existing task and saves it to the backend as a fresh task
  Future<TodayTask> duplicateTask(dynamic id) async {
    final original = await getTaskById(id);
    if (original == null) throw StateError('Task not found: $id');

    final now = DateTime.now();
    final copy = original.copyWith(
      id: 0, // Fresh auto-incremented ID assigned by DB
      title: '${original.title} (Copy)',
      status: 'Pending',
      createdAt: now,
      updatedAt: now,
    );
    return await insertTask(copy);
  }
}
