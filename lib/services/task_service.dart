import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/task_model.dart';
import '../models/user_model.dart';
import '../services/api_config.dart';

import '../services/auth_service.dart';

class TaskService {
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

  // Create a new task
  Future<void> createTask(TaskModel task) async {
    try {
      final token = await _getToken();
      if (token != null) {
        await http.post(
          Uri.parse('${ApiConfig.baseUrl}/core/tasks'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'title': task.title,
            'description': task.description,
            'status': task.status,
            'priority': task.priority,
            'assigned_to': task.assignedTo,
            'due_date': task.dueDate?.toIso8601String(),
          }),
        );
      }
    } catch (_) {}
  }

  // Update task fields
  Future<void> updateTask(String taskId, Map<String, dynamic> data) async {
    // API logic for PATCH goes here
  }

  // Stream all tasks (for Admin overview)
  Stream<List<TaskModel>> streamAllTasks() async* {
    try {
      final token = await _getToken();
      if (token != null) {
        final response = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/core/tasks'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
        );
        if (response.statusCode == 200) {
          final List<dynamic> data = jsonDecode(response.body);
          yield data.map((json) => TaskModel.fromMap(json, json['id'].toString())).toList();
        } else {
          yield [];
        }
      } else {
        yield [];
      }
    } catch (_) {
      yield [];
    }
  }

  // Stream tasks assigned to a specific employee by ID
  Stream<List<TaskModel>> streamTasksForEmployee(String employeeUid) async* {
    yield* streamAllTasks().map((tasks) => tasks.where((t) => t.assignedTo == employeeUid).toList());
  }

  // Stream tasks assigned to a specific employee by Name
  Stream<List<TaskModel>> streamTasksForEmployeeByName(
    String employeeName,
  ) async* {
    yield* streamAllTasks().map((tasks) => tasks.where((t) => t.assignedTo == employeeName).toList());
  }

  // Confirm task by employee
  Future<void> confirmTask(String taskId, String status, String message) async {
    // API logic for PATCH goes here
  }

  // Get list of employees to assign tasks to
  Future<List<UserModel>> getEmployees() async {
    try {
      final token = await _getToken();
      if (token != null) {
        final response = await http.get(
          Uri.parse('${ApiConfig.baseUrl}/core/employees'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
        );
        if (response.statusCode == 200) {
          final List<dynamic> data = jsonDecode(response.body);
          return data.map((json) => UserModel(
            uid: json['id'].toString(),
            email: json['email'] ?? '',
            name: json['name'] ?? '',
            role: json['role'] ?? 'Employee',
          )).toList();
        }
      }
    } catch (_) {}
    return [];
  }
}
