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
import 'profile_provider.dart';
import 'auth_provider.dart';
import 'impersonation_provider.dart';

// ---- Project Tasks Provider ----
final projectTasksProvider =
    StateNotifierProvider<ProjectTasksNotifier, List<ProjectTask>>((ref) {
      return ProjectTasksNotifier(ref);
    });

class ProjectTasksNotifier extends StateNotifier<List<ProjectTask>> {
  final Ref _ref;
  Timer? _pollingTimer;

  ProjectTasksNotifier(Ref ref) : _ref = ref, super([]) {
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
    String status = 'Pending',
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
            'status': status,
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
          try {
            _ref.invalidate(projectScopedTasksProvider(projectId));
          } catch (_) {}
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
      status: status,
      createdAt: DateTime.now(),
      dueDate: dueDate,
    );
    state = [newTask, ...state];
    try {
      _ref.invalidate(projectScopedTasksProvider(projectId));
    } catch (_) {}
  }

  Future<void> updateTaskStatus(String taskId, String newStatus) async {
    final prev = state.where((t) => t.id == taskId).firstOrNull;
    state = state
        .map((t) => t.id == taskId ? t.copyWith(status: newStatus) : t)
        .toList();
    if (prev != null) {
      try {
        _ref.invalidate(projectScopedTasksProvider(prev.projectId));
      } catch (_) {}
    }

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

  Future<void> updateTask({
    required String taskId,
    String? title,
    String? description,
    String? assignedTo,
    String? assignedEmployeeName,
    DateTime? dueDate,
    String? status,
  }) async {
    final prev = state.where((t) => t.id == taskId).firstOrNull;
    state = state.map((t) {
      if (t.id != taskId) return t;
      return t.copyWith(
        title: title ?? t.title,
        description: description ?? t.description,
        assignedTo: assignedTo ?? t.assignedTo,
        assignedEmployeeName: assignedEmployeeName ?? t.assignedEmployeeName,
        dueDate: dueDate ?? t.dueDate,
        status: status ?? t.status,
      );
    }).toList();
    if (prev != null) {
      try {
        _ref.invalidate(projectScopedTasksProvider(prev.projectId));
      } catch (_) {}
    }

    try {
      final token = await _getToken();
      if (token != null) {
        final body = <String, dynamic>{};
        if (title != null) body['title'] = title;
        if (description != null) body['description'] = description;
        if (assignedTo != null) body['assigned_to'] = assignedTo;
        if (assignedEmployeeName != null) body['assigned_employee_name'] = assignedEmployeeName;
        if (dueDate != null) body['due_date'] = dueDate.toIso8601String();
        if (status != null) body['status'] = status;

        await http.patch(
          Uri.parse('${ApiConfig.baseUrl}/core/tasks/$taskId'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode(body),
        );
      }
    } catch (e) {
      debugPrint("Error updating task via API: $e");
    }
  }

  Future<void> submitForReview(String taskId, String notes) async {
    final prev = state.where((t) => t.id == taskId).firstOrNull;
    state = state
        .map(
          (t) => t.id == taskId
              ? t.copyWith(githubLink: notes, status: 'Review')
              : t,
        )
        .toList();
    if (prev != null) {
      try {
        _ref.invalidate(projectScopedTasksProvider(prev.projectId));
      } catch (_) {}
    }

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
    final prev = state.where((t) => t.id == taskId).firstOrNull;
    state = state
        .map(
          (t) => t.id == taskId
              ? t.copyWith(status: 'Rejected', rejectionReason: reason)
              : t,
        )
        .toList();
    if (prev != null) {
      try {
        _ref.invalidate(projectScopedTasksProvider(prev.projectId));
      } catch (_) {}
    }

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

  Future<void> sendToRework(String taskId, String reason) async {
    final prev = state.where((t) => t.id == taskId).firstOrNull;
    state = state
        .map(
          (t) => t.id == taskId
              ? t.copyWith(status: 'Rework', rejectionReason: reason)
              : t,
        )
        .toList();
    if (prev != null) {
      try {
        _ref.invalidate(projectScopedTasksProvider(prev.projectId));
      } catch (_) {}
    }

    try {
      final token = await _getToken();
      if (token != null) {
        await http.patch(
          Uri.parse('${ApiConfig.baseUrl}/core/tasks/$taskId'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'status': 'Rework', 'rejection_reason': reason}),
        );
      }
    } catch (e) {
      debugPrint("Error sending task for rework: $e");
    }
  }

  Future<void> reworkTask(String taskId) async {
    await updateTaskStatus(taskId, 'In Progress');
  }

  Future<void> deleteTask(String taskId) async {
    final prev = state.where((t) => t.id == taskId).firstOrNull;
    state = state.where((t) => t.id != taskId).toList();
    if (prev != null) {
      try {
        _ref.invalidate(projectScopedTasksProvider(prev.projectId));
      } catch (_) {}
    }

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

      final currentUser = ref.watch(currentUserProvider).asData?.value;
      final userProfile = ref.watch(profileProvider);
      final impersonation = ref.watch(impersonationProvider);

      final empName = params.employeeName.trim().toLowerCase();
      final empId = impersonation.isImpersonating
          ? (impersonation.impersonatedEmployeeId?.trim().toLowerCase() ?? '')
          : ((currentUser?.employeeId?.isNotEmpty == true)
              ? currentUser!.employeeId!.trim().toLowerCase()
              : userProfile.employeeId.trim().toLowerCase());

      final matched = projectTasks.where((t) {
        final assignedTo = t.assignedTo.trim().toLowerCase();
        final assignedEmpName = t.assignedEmployeeName?.trim().toLowerCase() ?? '';

        // Match by employeeId if available
        if (empId.isNotEmpty && (assignedTo == empId || assignedEmpName == empId)) {
          return true;
        }

        // Match by employeeName
        if (empName.isNotEmpty) {
          if (assignedTo == empName || assignedEmpName == empName) {
            return true;
          }
          if (assignedEmpName.isNotEmpty &&
              (assignedEmpName.contains(empName) || empName.contains(assignedEmpName))) {
            return true;
          }
          if (assignedTo.isNotEmpty &&
              (assignedTo.contains(empName) || empName.contains(assignedTo))) {
            return true;
          }
        }
        return false;
      }).toList();

      return matched;
    });

// ---- Project-Scoped All Tasks Provider ----
// Fetches ALL authorized tasks for a specific project via GET /core/projects/{id}/tasks.
// Unlike projectTasksProvider (which uses /core/tasks and is pre-filtered by employee role),
// this uses the project-scoped endpoint that returns all tasks visible to the authorized user
// (any project member, manager, or admin). Used for the "All Tasks" view in Task Distribution.
final projectScopedTasksProvider =
    StateNotifierProvider.family<ProjectScopedTasksNotifier, List<ProjectTask>, String>(
  (ref, projectId) => ProjectScopedTasksNotifier(projectId),
);

class ProjectScopedTasksNotifier extends StateNotifier<List<ProjectTask>> {
  final String projectId;
  Timer? _pollingTimer;

  ProjectScopedTasksNotifier(this.projectId) : super([]) {
    _fetchFromApi();
    _startPolling();
  }

  void _startPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _fetchFromApi(silent: true);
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

  Future<void> _fetchFromApi({bool silent = false}) async {
    try {
      final token = await _getToken();
      if (token == null) {
        if (!silent) state = [];
        return;
      }

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/tasks'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        final newTasks = data
            .map((json) => ProjectTask.fromMap(json, json['id'].toString()))
            .toList();
        // Only update state if data changed to avoid unnecessary rebuilds
        if (newTasks.toString() != state.toString()) {
          state = newTasks;
        }
      } else if (response.statusCode == 403 || response.statusCode == 404) {
        // Not authorized for this project or not found — return empty, don't error
        if (!silent) state = [];
      } else {
        if (!silent) state = [];
      }
    } catch (e) {
      debugPrint('ProjectScopedTasksNotifier[$projectId] API error: $e');
      if (!silent) state = [];
    }
  }

  Future<void> refresh() => _fetchFromApi();

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }
}
