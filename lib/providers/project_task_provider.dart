import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/project_task_model.dart';
import '../services/api_config.dart';
import '../services/auth_service.dart';

// ---- Project Tasks Provider ----
final projectTasksProvider =
    StateNotifierProvider<ProjectTasksNotifier, List<ProjectTask>>((ref) {
      return ProjectTasksNotifier(ref);
    });

class ProjectTasksNotifier extends StateNotifier<List<ProjectTask>> {
  Timer? _pollingTimer;

  ProjectTasksNotifier(Ref ref) : super([]) {
    _fetchTasksFromApi();
    _startPolling();
  }

  void _startPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _fetchTasksFromApi(silent: true);
    });
  }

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

  Future<void> _fetchTasksFromApi({bool silent = false}) async {
    try {
      final token = await _getToken();
      if (token == null) {
        if (!silent) state = [];
        return;
      }

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/tasks'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        if (data.isNotEmpty) {
          final newTasks = data.map((json) => ProjectTask.fromMap(json, json['id'].toString())).toList();
          // Only update state if data changed to avoid unnecessary rebuilds
          if (newTasks.toString() != state.toString()) {
            state = newTasks;
          }
        } else {
          if (!silent || state.isNotEmpty) state = [];
        }
      } else {
        if (!silent) state = [];
      }
    } catch (e) {
      debugPrint("ProjectTasksNotifier API error: $e");
      if (!silent) state = [];
    }
  }

  Future<void> refresh() => _fetchTasksFromApi();

  Future<void> addTask({
    required String projectId,
    required String title,
    required String description,
    required String assignedTo,
    String? assignedEmployeeName,
    required String priority,
    required DateTime dueDate,
  }) async {
    try {
      final token = await _getToken();
      if (token != null) {
        final response = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/tasks'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'title': title,
            'description': description,
            'status': 'Pending',
            'priority': priority,
            'project_id': int.tryParse(projectId),
            'assigned_to': assignedTo,
            'assigned_employee_name': assignedEmployeeName,
            'due_date': dueDate.toIso8601String(),
          }),
        );
        if (response.statusCode == 201) {
          final data = jsonDecode(response.body);
          final newTask = ProjectTask.fromMap(data, data['id'].toString());
          state = [newTask, ...state];
          return;
        }
      }
    } catch (e) {
      debugPrint("Error adding task to API: $e");
    }

    final newId = "task_${DateTime.now().millisecondsSinceEpoch}";
    final newTask = ProjectTask(
      id: newId,
      projectId: projectId,
      title: title,
      description: description,
      assignedTo: assignedTo,
      assignedEmployeeName: assignedEmployeeName,
      priority: priority,
      status: 'Pending',
      createdAt: DateTime.now(),
      dueDate: dueDate,
    );
    state = [newTask, ...state];
  }

  Future<void> updateTaskStatus(String taskId, String newStatus) async {
    state = state
        .map((t) => t.id == taskId ? t.copyWith(status: newStatus) : t)
        .toList();

    try {
      final token = await _getToken();
      if (token != null) {
        await http.patch(
          Uri.parse('${ApiConfig.baseUrl}/core/tasks/$taskId'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'status': newStatus}),
        );
      }
    } catch (e) {
      debugPrint("Error updating task status via API: $e");
    }
  }

  Future<void> submitForReview(String taskId, String notes) async {
    state = state
        .map(
          (t) => t.id == taskId
              ? t.copyWith(githubLink: notes, status: 'Review')
              : t,
        )
        .toList();

    try {
      final token = await _getToken();
      if (token != null) {
        await http.patch(
          Uri.parse('${ApiConfig.baseUrl}/core/tasks/$taskId'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'status': 'Review', 'github_link': notes}),
        );
      }
    } catch (e) {
      debugPrint("Error submitting task for review: $e");
    }
  }

  Future<void> approveTask(String taskId) async {
    await updateTaskStatus(taskId, 'Done');
  }

  Future<void> rejectTask(String taskId, String reason) async {
    state = state
        .map(
          (t) => t.id == taskId
              ? t.copyWith(status: 'Rejected', rejectionReason: reason)
              : t,
        )
        .toList();

    try {
      final token = await _getToken();
      if (token != null) {
        await http.patch(
          Uri.parse('${ApiConfig.baseUrl}/core/tasks/$taskId'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'status': 'Rejected', 'rejection_reason': reason}),
        );
      }
    } catch (e) {
      debugPrint("Error rejecting task: $e");
    }
  }

  Future<void> reworkTask(String taskId) async {
    await updateTaskStatus(taskId, 'Running');
  }

  Future<void> deleteTask(String taskId) async {
    state = state.where((t) => t.id != taskId).toList();

    try {
      final token = await _getToken();
      if (token != null) {
        await http.delete(
          Uri.parse('${ApiConfig.baseUrl}/core/tasks/$taskId'),
          headers: {'Authorization': 'Bearer $token'},
        );
      }
    } catch (e) {
      debugPrint("Error deleting task from API: $e");
    }
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }
}

// ---- Derived Providers ----
final tasksForProjectProvider = Provider.family<List<ProjectTask>, String>((
  ref,
  projectId,
) {
  final allTasks = ref.watch(projectTasksProvider);
  return allTasks.where((t) => t.projectId == projectId).toList();
});

final tasksForEmployeeInProjectProvider =
    Provider.family<
      List<ProjectTask>,
      ({String projectId, String employeeName})
    >((ref, params) {
      final allTasks = ref.watch(projectTasksProvider);
      final projectTasks = allTasks.where((t) => t.projectId == params.projectId).toList();

      final matched = projectTasks
          .where(
            (t) =>
                t.assignedTo.toLowerCase().contains(params.employeeName.toLowerCase()) ||
                params.employeeName.toLowerCase().contains(t.assignedTo.toLowerCase()) ||
                (t.assignedEmployeeName != null &&
                 (t.assignedEmployeeName!.toLowerCase().contains(params.employeeName.toLowerCase()) ||
                  params.employeeName.toLowerCase().contains(t.assignedEmployeeName!.toLowerCase()))),
          )
          .toList();

      return matched.isEmpty ? projectTasks : matched;
    });
