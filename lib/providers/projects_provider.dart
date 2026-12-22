import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/project_model.dart';
import '../models/project_task_model.dart';
import '../services/project_service.dart';
import 'notification_provider.dart';
import 'profile_provider.dart';
import 'auth_provider.dart';
import 'project_task_provider.dart';

import 'impersonation_provider.dart';

// ─── Service Provider ─────────────────────────────────────────
final projectServiceProvider = Provider<ProjectService>((ref) => ProjectService());

// ─── Main Projects StateNotifier Provider ─────────────────────
final projectsProvider =
    StateNotifierProvider<ProjectsNotifier, List<ProjectModel>>((ref) {
  final service = ref.read(projectServiceProvider);
  return ProjectsNotifier(ref, service)..load();
});

// ─── Dynamic Projects Provider ────────────────────────────────
final dynamicProjectsProvider = Provider<List<ProjectModel>>((ref) {
  return ref.watch(projectsProvider).where((p) => p.isRealProject).toList();
});

// ─── Employee Filtered Projects Provider ───────────────────────
final employeeProjectsProvider = Provider<List<ProjectModel>>((ref) {
  final projects = ref.watch(projectsProvider).where((p) => p.isRealProject).toList();
  final currentUser = ref.watch(currentUserProvider).asData?.value;
  final userProfile = ref.watch(profileProvider);
  final impersonation = ref.watch(impersonationProvider);

  // Admins see all projects ONLY when NOT impersonating a specific employee
  if (!impersonation.isImpersonating && currentUser != null && (currentUser.role.toUpperCase() == 'ADMIN')) {
    return projects;
  }

  // Non-admin employees who are directly logged in (not impersonating)
  // receive their exact authorized projects list directly from the backend /core/projects RBAC filter.
  if (!impersonation.isImpersonating && currentUser != null && (currentUser.role.toUpperCase() != 'ADMIN')) {
    return projects;
  }

  final empName = impersonation.isImpersonating
      ? (impersonation.impersonatedEmployeeName?.trim() ?? '')
      : ((currentUser?.name.isNotEmpty == true)
          ? currentUser!.name.trim()
          : userProfile.name.trim());

  final empId = impersonation.isImpersonating
      ? (impersonation.impersonatedEmployeeId?.trim() ?? empName)
      : ((currentUser?.employeeId?.isNotEmpty == true)
          ? currentUser!.employeeId!.trim()
          : (userProfile.employeeId.trim().isNotEmpty ? userProfile.employeeId.trim() : empName));

  if (empId.isEmpty && empName.isEmpty) {
    return const <ProjectModel>[];
  }

  final allTasks = ref.watch(projectTasksProvider);
  final eNameLower = empName.toLowerCase();
  final eIdLower = empId.toLowerCase();

  final matched = projects.where((p) {
    // 1. Check Project Manager relationship (by ID or exact name)
    if (eIdLower.isNotEmpty && p.managerId != null && p.managerId!.toLowerCase() == eIdLower) {
      return true;
    }
    if (eNameLower.isNotEmpty && p.manager.toLowerCase() == eNameLower) {
      return true;
    }

    // 2. Check Project Members relationship (by ID or name)
    if (p.members.isNotEmpty) {
      final isMember = p.members.any((m) {
        final mId = m.employeeId.toLowerCase().trim();
        final mName = m.employeeName.toLowerCase().trim();
        return (eIdLower.isNotEmpty && mId == eIdLower) ||
            (eNameLower.isNotEmpty && mName == eNameLower) ||
            (eNameLower.isNotEmpty && (mName.contains(eNameLower) || eNameLower.contains(mName)));
      });
      if (isMember) return true;
    }

    // Fallback for teamMembers string array
    if (p.teamMembers.isNotEmpty && eNameLower.isNotEmpty) {
      if (p.teamMembers.any((m) {
        final mLower = m.toLowerCase().trim();
        return mLower == eNameLower || mLower == eIdLower;
      })) {
        return true;
      }
    }

    // 3. Check Task Assignment relationship (both ID and name)
    final hasAssignedTask = allTasks.any((t) {
      if (t.projectId != p.id) return false;
      final assignedTo = t.assignedTo.toLowerCase().trim();
      final assignedName = t.assignedEmployeeName?.toLowerCase().trim() ?? '';
      if (eIdLower.isNotEmpty && (assignedTo == eIdLower || assignedName == eIdLower)) {
        return true;
      }
      if (eNameLower.isNotEmpty &&
          (assignedTo == eNameLower ||
           assignedName == eNameLower ||
           assignedName.contains(eNameLower) ||
           assignedTo.contains(eNameLower))) {
        return true;
      }
      return false;
    });
    if (hasAssignedTask) return true;

    return false;
  }).toList();

  return matched;
});

// ─── Role-Based Budget Visibility Provider ─────────────────────
final canViewProjectBudgetProvider = Provider.family<bool, ProjectModel>((ref, project) {
  final currentUser = ref.watch(currentUserProvider).asData?.value;
  if (currentUser != null && currentUser.role.toUpperCase() == 'ADMIN') {
    return true;
  }

  final userProfile = ref.watch(profileProvider);
  final empId = (currentUser?.employeeId?.isNotEmpty == true)
      ? currentUser!.employeeId!.trim()
      : userProfile.employeeId.trim();
  final empName = (currentUser?.name.isNotEmpty == true)
      ? currentUser!.name.trim()
      : userProfile.name.trim();

  // Project manager is authorized to see budget
  if (empId.isNotEmpty && project.managerId != null && project.managerId == empId) {
    return true;
  }
  if (empName.isNotEmpty && project.manager.toLowerCase() == empName.toLowerCase()) {
    return true;
  }

  return false;
});

// ─── Projects Notifier ─────────────────────────────────────────
class ProjectsNotifier extends StateNotifier<List<ProjectModel>> {
  final Ref _ref;
  final ProjectService _service;
  bool _isLoading = false;

  ProjectsNotifier(this._ref, this._service) : super([]) {
    load();
  }

  bool get isLoading => _isLoading;

  Future<void> load({bool includeArchived = true}) async {
    _isLoading = true;
    try {
      final projects = await _service.fetchProjects(includeArchived: includeArchived);
      state = projects;
    } catch (e) {
      debugPrint('ProjectsNotifier.load error: $e');
    } finally {
      _isLoading = false;
    }
  }

  Future<void> refresh() => load();

  // ── Create Project ──
  Future<ProjectModel> addProject(ProjectModel project) async {
    final created = await _service.createProject(project);
    if (created != null) {
      state = [created, ...state];
      _notify('New project added: ${created.projectName}', LucideIcons.briefcase);
      return created;
    }
    throw Exception('Failed to create project');
  }

  // Alias for backward compatibility
  Future<void> add(ProjectModel p) async => await addProject(p);

  // ── Update Project ──
  Future<ProjectModel> updateProject(String id, Map<String, dynamic> data) async {
    final updated = await _service.updateProject(id, data);
    if (updated != null) {
      state = state.map((p) => p.id == id ? updated : p).toList();
      _notify('Project "${updated.projectName}" updated', LucideIcons.refreshCw);
      return updated;
    }
    throw Exception('Failed to update project');
  }

  // ── Update Status ──
  Future<void> updateStatus(String id, String status) async {
    await updateProject(id, {'status': status});
  }

  // ── Archive / Unarchive ──
  Future<void> archiveProject(String id) async {
    final updated = await _service.archiveProject(id);
    if (updated != null) {
      state = state.map((p) => p.id == id ? updated : p).toList();
      _notify('Project "${updated.projectName}" archived', LucideIcons.archive);
    }
  }

  Future<void> unarchiveProject(String id) async {
    final updated = await _service.unarchiveProject(id);
    if (updated != null) {
      state = state.map((p) => p.id == id ? updated : p).toList();
      _notify('Project "${updated.projectName}" unarchived', LucideIcons.archiveRestore);
    }
  }

  // ── Delete Project ──
  Future<void> deleteProject(String id) async {
    final proj = state.where((p) => p.id == id).firstOrNull;
    final name = proj?.projectName ?? 'Project';
    await _service.deleteProject(id);
    state = state.where((p) => p.id != id).toList();
    _notify('Project "$name" deleted', LucideIcons.trash2);
  }

  // Alias for backward compatibility
  Future<void> delete(String id) async => await deleteProject(id);

  // ── Members ──
  Future<void> addMember(String projectId, String employeeId, String employeeName, {String role = 'Member'}) async {
    final newMember = await _service.addProjectMember(projectId, employeeId, employeeName, role: role);
    if (newMember != null) {
      final updated = await loadProjectDetail(projectId);
      if (updated == null) {
        state = state.map((p) {
          if (p.id == projectId) {
            final updatedMembers = [...p.members, newMember];
            return p.copyWith(
              members: updatedMembers,
              memberCount: updatedMembers.length,
              teamMembers: updatedMembers.map((m) => m.employeeName).toList(),
            );
          }
          return p;
        }).toList();
      }
      _notify('Added $employeeName to project', LucideIcons.userPlus);
    }
  }

  Future<void> removeMember(String projectId, String employeeId) async {
    await _service.removeProjectMember(projectId, employeeId);
    final updated = await loadProjectDetail(projectId);
    if (updated == null) {
      state = state.map((p) {
        if (p.id == projectId) {
          final updatedMembers = p.members.where((m) => m.employeeId != employeeId).toList();
          return p.copyWith(
            members: updatedMembers,
            memberCount: updatedMembers.length,
            teamMembers: updatedMembers.map((m) => m.employeeName).toList(),
          );
        }
        return p;
      }).toList();
    }
  }

  // ── Tasks ──
  Future<ProjectTask> addTask(String projectId, ProjectTask task) async {
    final created = await _service.createProjectTask(projectId, task);
    if (created != null) {
      // Reload project to get updated progress from backend
      final updatedProj = await _service.fetchProjectDetail(projectId);
      if (updatedProj != null) {
        state = state.map((p) => p.id == projectId ? updatedProj : p).toList();
      }
      _notify('New task added: ${created.title}', LucideIcons.checkSquare);
      return created;
    }
    throw Exception('Failed to create task');
  }

  Future<void> updateTaskStatus(String projectId, String taskId, String newStatus) async {
    await _service.updateTask(taskId, {'status': newStatus});
    // Fetch refreshed project with backend authoritative progress
    final updatedProj = await _service.fetchProjectDetail(projectId);
    if (updatedProj != null) {
      state = state.map((p) => p.id == projectId ? updatedProj : p).toList();
    }
  }

  Future<void> deleteTask(String projectId, String taskId) async {
    await _service.deleteTask(taskId);
    final updatedProj = await _service.fetchProjectDetail(projectId);
    if (updatedProj != null) {
      state = state.map((p) => p.id == projectId ? updatedProj : p).toList();
    }
  }

  // ── Load Full Detail for a Project ──
  Future<ProjectModel?> loadProjectDetail(String id) async {
    final detail = await _service.fetchProjectDetail(id);
    if (detail != null) {
      final index = state.indexWhere((p) => p.id == id);
      if (index >= 0) {
        state = [
          for (int i = 0; i < state.length; i++)
            if (i == index) detail else state[i]
        ];
      } else {
        state = [detail, ...state];
      }
    }
    return detail;
  }

  void _notify(String title, IconData icon) {
    Future.microtask(() {
      try {
        final notifProvider = _ref.read(notificationProvider.notifier);
        notifProvider.addNotification(
          AppNotification(title: title, time: 'Just now', icon: icon),
        );
      } catch (_) {}
    });
  }
}
