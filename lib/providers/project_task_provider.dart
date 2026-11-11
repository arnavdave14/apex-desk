import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;
import '../models/project_task_model.dart';
import '../services/api_client.dart';
import 'profile_provider.dart';
import 'auth_provider.dart';
import 'impersonation_provider.dart';

bool _tasksDiffer(List<ProjectTask> next, List<ProjectTask> curr) {
  if (next.length != curr.length) return true;
  for (int i = 0; i < next.length; i++) {
    final a = next[i];
    final b = curr[i];
    if (a.id != b.id ||
        a.title != b.title ||
        a.status != b.status ||
        a.priority != b.priority ||
        a.assignedTo != b.assignedTo ||
        a.rejectionReason != b.rejectionReason ||
        a.githubLink != b.githubLink ||
        a.dueDate != b.dueDate) {
      return true;
    }
  }
  return false;
}

// ---- Project Tasks Provider ----
final projectTasksProvider =
    StateNotifierProvider<ProjectTasksNotifier, List<ProjectTask>>((ref) {
      return ProjectTasksNotifier(ref);
    });

class ProjectTasksNotifier extends StateNotifier<List<ProjectTask>> {
  final Ref _ref;
  final ApiClient _api = ApiClient.instance;
  Timer? _pollingTimer;

  ProjectTasksNotifier(Ref ref) : _ref = ref, super([]) {
    _fetchTasksFromApi();
    _startPolling();
  }

  void _startPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _fetchTasksFromApi(silent: true);
    });
  }

  void _invalidateScoped(String projectId) {
    try {
      _ref.invalidate(projectScopedTasksProvider(projectId));
    } catch (_) {}
  }

  Future<void> _fetchTasksFromApi({bool silent = false}) async {
    try {
      final token = await _api.getToken();
      if (token == null) {
        if (!silent) state = [];
        return;
      }

      final response = await _api.get('/core/tasks');
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        if (data.isNotEmpty) {
          final newTasks = data
              .map((json) => ProjectTask.fromMap(json, json['id'].toString()))
              .toList();
          if (_tasksDiffer(newTasks, state)) {
            state = newTasks;
          }
        } else if (!silent || state.isNotEmpty) {
          state = [];
        }
      } else if (!silent) {
        state = [];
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
      final token = await _api.getToken();
      if (token != null) {
        final response = await _api.post(
          '/core/projects/$projectId/tasks',
          body: {
            'title': title,
            'description': description,
            'status': status,
            'priority': priority,
            'project_id': int.tryParse(projectId),
            'assigned_to': assignedTo,
            'assigned_employee_name': assignedEmployeeName,
            'due_date': dueDate.toIso8601String(),
          },
        );
        if (response.statusCode == 201) {
          final data = jsonDecode(response.body);
          final newTask = ProjectTask.fromMap(data, data['id'].toString());
          state = [newTask, ...state];
          _invalidateScoped(projectId);
          return;
        }
      }
    } catch (e) {
      debugPrint("Error adding task to API: $e");
    }

    final newTask = ProjectTask(
      id: "task_${DateTime.now().millisecondsSinceEpoch}",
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
    _invalidateScoped(projectId);
  }

  Future<void> _patchRemoteTask(
    String taskId,
    Map<String, dynamic> body,
    String label,
  ) async {
    try {
      final token = await _api.getToken();
      if (token != null) {
        await _api.patch('/core/tasks/$taskId', body: body);
      }
    } catch (e) {
      debugPrint("Error $label: $e");
    }
  }

  Future<void> _mutateTask(
    String taskId,
    ProjectTask Function(ProjectTask) transform,
    Map<String, dynamic> body,
    String label,
  ) async {
    final prev = state.where((t) => t.id == taskId).firstOrNull;
    state = state.map((t) => t.id == taskId ? transform(t) : t).toList();
    if (prev != null) _invalidateScoped(prev.projectId);
    await _patchRemoteTask(taskId, body, label);
  }

  Future<void> updateTaskStatus(String taskId, String newStatus) => _mutateTask(
        taskId,
        (t) => t.copyWith(status: newStatus),
        {'status': newStatus},
        'updating task status via API',
      );

  Future<void> updateTask({
    required String taskId,
    String? title,
    String? description,
    String? assignedTo,
    String? assignedEmployeeName,
    DateTime? dueDate,
    String? status,
  }) {
    final body = <String, dynamic>{
      if (title != null) 'title': title,
      if (description != null) 'description': description,
      if (assignedTo != null) 'assigned_to': assignedTo,
      if (assignedEmployeeName != null) 'assigned_employee_name': assignedEmployeeName,
      if (dueDate != null) 'due_date': dueDate.toIso8601String(),
      if (status != null) 'status': status,
    };
    return _mutateTask(
      taskId,
      (t) => t.copyWith(
        title: title ?? t.title,
        description: description ?? t.description,
        assignedTo: assignedTo ?? t.assignedTo,
        assignedEmployeeName: assignedEmployeeName ?? t.assignedEmployeeName,
        dueDate: dueDate ?? t.dueDate,
        status: status ?? t.status,
      ),
      body,
      'updating task via API',
    );
  }

  Future<void> submitForReview(String taskId, String notes) => _mutateTask(
        taskId,
        (t) => t.copyWith(githubLink: notes, status: 'Review'),
        {'status': 'Review', 'github_link': notes},
        'submitting task for review',
      );

  Future<void> approveTask(String taskId) => updateTaskStatus(taskId, 'Done');

  Future<void> rejectTask(String taskId, String reason) => _mutateTask(
        taskId,
        (t) => t.copyWith(status: 'Rejected', rejectionReason: reason),
        {'status': 'Rejected', 'rejection_reason': reason},
        'rejecting task',
      );

  Future<void> sendToRework(String taskId, String reason) => _mutateTask(
        taskId,
        (t) => t.copyWith(status: 'Rework', rejectionReason: reason),
        {'status': 'Rework', 'rejection_reason': reason},
        'sending task for rework',
      );

  Future<void> reworkTask(String taskId) =>
      updateTaskStatus(taskId, 'In Progress');

  Future<void> deleteTask(String taskId) async {
    final prev = state.where((t) => t.id == taskId).firstOrNull;
    state = state.where((t) => t.id != taskId).toList();
    if (prev != null) _invalidateScoped(prev.projectId);

    try {
      final token = await _api.getToken();
      if (token != null) {
        await _api.delete('/core/tasks/$taskId');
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

      return projectTasks.where((t) {
        final assignedTo = t.assignedTo.trim().toLowerCase();
        final assignedEmpName = t.assignedEmployeeName?.trim().toLowerCase() ?? '';

        if (empId.isNotEmpty && (assignedTo == empId || assignedEmpName == empId)) {
          return true;
        }
        if (empName.isNotEmpty) {
          if (assignedTo == empName || assignedEmpName == empName) return true;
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
    });

// ---- Project-Scoped All Tasks Provider ----
final projectScopedTasksProvider =
    StateNotifierProvider.family<ProjectScopedTasksNotifier, List<ProjectTask>, String>(
  (ref, projectId) => ProjectScopedTasksNotifier(projectId),
);

class ProjectScopedTasksNotifier extends StateNotifier<List<ProjectTask>> {
  final String projectId;
  final ApiClient _api = ApiClient.instance;
  Timer? _pollingTimer;

  ProjectScopedTasksNotifier(this.projectId) : super([]) {
    _fetchFromApi();
    _startPolling();
  }

  void _startPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _fetchFromApi(silent: true);
    });
  }

  Future<void> _fetchFromApi({bool silent = false}) async {
    try {
      final token = await _api.getToken();
      if (token == null) {
        if (!silent) state = [];
        return;
      }

      final response = await _api.get('/core/projects/$projectId/tasks');
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        final newTasks = data
            .map((json) => ProjectTask.fromMap(json, json['id'].toString()))
            .toList();
        if (_tasksDiffer(newTasks, state)) {
          state = newTasks;
        }
      } else if (!silent) {
        state = [];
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
