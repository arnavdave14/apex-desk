import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../models/today_task_model.dart';
import '../services/api_config.dart';

class TaskRepository {
  TaskRepository._internal();
  static final TaskRepository instance = TaskRepository._internal();

  Future<String?> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('jwt_token');
  }

  Future<List<TodayTask>> getAllTasks() async {
    try {
      final token = await _getToken();
      if (token == null) return [];

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/tasks'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) {
          json['id'] = json['id'].toString();
          return TodayTask.fromMap(json);
        }).toList();
      }
    } catch (_) {}
    return [];
  }

  Future<TodayTask?> getTaskById(String id) async {
    final tasks = await getAllTasks();
    try {
      return tasks.firstWhere((t) => t.id == id);
    } catch (_) {
      return null;
    }
  }

  Future<void> insertTask(TodayTask task) async {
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
            'assigned_to': task.assignedEmployeeId,
            'due_date': task.dueDatetime?.toIso8601String(),
          }),
        );
      }
    } catch (_) {}
  }

  Future<void> updateTask(TodayTask task) async {
    // API logic for PATCH goes here
  }

  Future<void> updateStatus(String id, String newStatus) async {
    // API logic for PATCH goes here
  }

  Future<void> deleteTask(String id) async {
    try {
      final token = await _getToken();
      if (token != null) {
        await http.delete(
          Uri.parse('${ApiConfig.baseUrl}/core/tasks/$id'),
          headers: {'Authorization': 'Bearer $token'},
        );
      }
    } catch (_) {}
  }

  Future<TodayTask> duplicateTask(String id) async {
    final original = await getTaskById(id);
    if (original == null) throw StateError('Task not found: $id');

    final now = DateTime.now();
    final copy = original.copyWith(
      id: 'task_${const Uuid().v4().replaceAll('-', '').substring(0, 8)}',
      title: '${original.title} (Copy)',
      status: 'Pending',
      createdAt: now,
      updatedAt: now,
    );
    await insertTask(copy);
    return copy;
  }
}
