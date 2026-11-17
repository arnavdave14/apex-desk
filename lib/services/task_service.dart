import 'dart:async';
import 'dart:convert';
import '../models/task_daily_update_model.dart';
import '../models/task_model.dart';
import '../models/user_model.dart';
import 'api_client.dart';

class TaskService {
  final ApiClient _api = ApiClient.instance;

  Future<void> createTask(TaskModel task) async {
    final token = await _api.getToken();
    if (token == null) {
      throw Exception('Authentication required to create task');
    }
    final response = await _api.post('/core/tasks', body: {
      'title': task.title,
      'description': task.description,
      'status': task.status,
      'priority': task.priority,
      'assigned_to': task.assignedTo,
      'due_date': task.dueDate?.toIso8601String(),
    });
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
        ApiClient.extractError(response, fallback: 'Failed to create task'),
      );
    }
  }

  Future<void> updateTask(String taskId, Map<String, dynamic> data) async {
    final token = await _api.getToken();
    if (token == null) {
      throw Exception('Authentication required to update task');
    }
    final response = await _api.patch('/core/tasks/$taskId', body: data);
    if (response.statusCode != 200) {
      throw Exception(
        ApiClient.extractError(response, fallback: 'Failed to update task'),
      );
    }
  }

  Stream<List<TaskModel>> streamAllTasks() async* {
    try {
      final token = await _api.getToken();
      if (token != null) {
        final response = await _api.get('/core/tasks');
        if (response.statusCode == 200) {
          final List<dynamic> data = jsonDecode(response.body);
          yield data
              .map((json) => TaskModel.fromMap(json, json['id'].toString()))
              .toList();
          return;
        }
      }
    } catch (_) {}
    yield [];
  }

  Stream<List<TaskModel>> streamTasksForEmployee(String employeeUid) async* {
    try {
      final token = await _api.getToken();
      if (token != null) {
        final response = await _api.get(
          '/core/tasks',
          queryParams: {'employee_id': employeeUid},
        );
        if (response.statusCode == 200) {
          final List<dynamic> data = jsonDecode(response.body);
          yield data
              .map((json) => TaskModel.fromMap(json, json['id'].toString()))
              .toList();
          return;
        }
      }
    } catch (_) {}
    yield* streamAllTasks()
        .map((tasks) => tasks.where((t) => t.assignedTo == employeeUid).toList());
  }

  Stream<List<TaskModel>> streamTasksForEmployeeByName(
    String employeeName,
  ) async* {
    yield* streamAllTasks()
        .map((tasks) => tasks.where((t) => t.assignedTo == employeeName).toList());
  }

  Future<void> confirmTask(String taskId, String status, String message) async {
    await updateTask(taskId, {'status': status});
  }

  Future<List<UserModel>> getEmployees() async {
    try {
      final token = await _api.getToken();
      if (token == null) return [];
      final response = await _api.get('/core/employees');
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data
            .map((json) => UserModel(
                  uid: json['id'].toString(),
                  email: json['email'] ?? '',
                  name: json['name'] ?? '',
                  role: json['role'] ?? 'Employee',
                ))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<List<TaskDailyUpdateModel>> getTaskDailyUpdates(int taskId) async {
    final response = await _api.get('/core/tasks/$taskId/updates');
    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      return data.map((e) => TaskDailyUpdateModel.fromJson(e)).toList();
    }
    throw Exception(ApiClient.extractError(response, fallback: 'Failed to load task updates'));
  }

  Future<TaskDailyUpdateModel> postTaskDailyUpdate({
    required int taskId,
    required String summary,
    String? blockers,
    double hoursSpent = 0.0,
    int progressPercent = 0,
    String? statusAfter,
  }) async {
    final response = await _api.post(
      '/core/tasks/$taskId/updates',
      body: {
        'summary': summary,
        if (blockers != null && blockers.trim().isNotEmpty) 'blockers': blockers.trim(),
        'hours_spent': hoursSpent,
        'progress_percent': progressPercent,
        if (statusAfter != null) 'status_after': statusAfter,
      },
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return TaskDailyUpdateModel.fromJson(jsonDecode(response.body));
    }
    throw Exception(ApiClient.extractError(response, fallback: 'Failed to post daily update'));
  }

  Future<List<TaskDailyUpdateModel>> getMyTaskUpdates() async {
    final response = await _api.get('/core/my-task-updates');
    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      return data.map((e) => TaskDailyUpdateModel.fromJson(e)).toList();
    }
    throw Exception(ApiClient.extractError(response, fallback: 'Failed to load daily updates'));
  }

  Future<List<TaskDailyUpdateModel>> getAdminTaskUpdates({String? employeeId, int? taskId}) async {
    final params = <String, String>{};
    if (employeeId != null && employeeId.isNotEmpty) params['employee_id'] = employeeId;
    if (taskId != null) params['task_id'] = taskId.toString();
    final response = await _api.get('/core/admin/task-updates', queryParams: params.isEmpty ? null : params);
    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      return data.map((e) => TaskDailyUpdateModel.fromJson(e)).toList();
    }
    throw Exception(ApiClient.extractError(response, fallback: 'Failed to load admin task updates'));
  }
}
