import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/project_model.dart';
import '../models/project_task_model.dart';
import '../services/api_config.dart';

import '../services/auth_service.dart';

class ProjectService {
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

  Map<String, String> _authHeaders(String token) => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      };

  // ─── Fetch Projects ──────────────────────────────────────────
  Future<List<ProjectModel>> fetchProjects({bool includeArchived = true}) async {
    try {
      final token = await _getToken();
      if (token != null) {
        final uri = Uri.parse('${ApiConfig.baseUrl}/core/projects?include_archived=$includeArchived');
        final response = await http.get(uri, headers: _authHeaders(token));
        ApiConfig.checkRevokedSession(response);

        if (response.statusCode == 200) {
          final List<dynamic> data = jsonDecode(response.body);
          return data.map((j) => ProjectModel.fromApi(j)).toList();
        }
      }
    } catch (e) {
      debugPrint('ProjectService.fetchProjects error: $e');
    }
    return const [];
  }

  // ─── Fetch Project Detail ────────────────────────────────────
  Future<ProjectModel?> fetchProjectDetail(String id) async {
    try {
      final token = await _getToken();
      if (token == null) return null;

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$id'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return ProjectModel.fromApi(data);
      }
    } catch (e) {
      debugPrint('ProjectService.fetchProjectDetail error: $e');
    }
    return null;
  }

  // ─── Create Project ──────────────────────────────────────────
  Future<ProjectModel?> createProject(ProjectModel project) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/projects'),
        headers: _authHeaders(token),
        body: jsonEncode(project.toCreateJson()),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 201) {
        return ProjectModel.fromApi(jsonDecode(response.body));
      }
      throw Exception('Create failed: ${response.statusCode} ${response.body}');
    } catch (e) {
      debugPrint('ProjectService.createProject error: $e');
      rethrow;
    }
  }

  // ─── Update Project ──────────────────────────────────────────
  Future<ProjectModel?> updateProject(String id, Map<String, dynamic> data) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');

      final response = await http.patch(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$id'),
        headers: _authHeaders(token),
        body: jsonEncode(data),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        return ProjectModel.fromApi(jsonDecode(response.body));
      }
      throw Exception('Update failed: ${response.statusCode} ${response.body}');
    } catch (e) {
      debugPrint('ProjectService.updateProject error: $e');
      rethrow;
    }
  }

  // ─── Archive / Unarchive Project ─────────────────────────────
  Future<ProjectModel?> archiveProject(String id) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$id/archive'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        return ProjectModel.fromApi(jsonDecode(response.body));
      }
      throw Exception('Archive failed: ${response.statusCode} ${response.body}');
    } catch (e) {
      debugPrint('ProjectService.archiveProject error: $e');
      rethrow;
    }
  }

  Future<ProjectModel?> unarchiveProject(String id) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$id/unarchive'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        return ProjectModel.fromApi(jsonDecode(response.body));
      }
      throw Exception('Unarchive failed: ${response.statusCode} ${response.body}');
    } catch (e) {
      debugPrint('ProjectService.unarchiveProject error: $e');
      rethrow;
    }
  }

  // ─── Delete Project ──────────────────────────────────────────
  Future<void> deleteProject(String id) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');

      final response = await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$id'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode != 200) {
        throw Exception('Delete failed: ${response.statusCode} ${response.body}');
      }
    } catch (e) {
      debugPrint('ProjectService.deleteProject error: $e');
      rethrow;
    }
  }

  // ─── Members ─────────────────────────────────────────────────
  Future<List<ProjectMemberModel>> fetchProjectMembers(String id) async {
    try {
      final token = await _getToken();
      if (token == null) return [];

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$id/members'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((j) => ProjectMemberModel.fromJson(j)).toList();
      }
    } catch (e) {
      debugPrint('ProjectService.fetchProjectMembers error: $e');
    }
    return [];
  }

  Future<ProjectMemberModel?> addProjectMember(
    String projectId,
    String employeeId,
    String employeeName, {
    String role = 'Member',
  }) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/members'),
        headers: _authHeaders(token),
        body: jsonEncode({
          'employee_id': employeeId,
          'employee_name': employeeName,
          'role': role,
        }),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 201) {
        return ProjectMemberModel.fromJson(jsonDecode(response.body));
      }
      String errorMsg = 'Add member failed: ${response.statusCode}';
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['detail'] != null) {
          errorMsg = decoded['detail'].toString();
        }
      } catch (_) {}
      throw Exception(errorMsg);
    } catch (e) {
      debugPrint('ProjectService.addProjectMember error: $e');
      rethrow;
    }
  }

  Future<void> removeProjectMember(String projectId, String employeeId) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');

      final response = await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/members/$employeeId'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode != 200) {
        String errorMsg = 'Remove member failed: ${response.statusCode}';
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map && decoded['detail'] != null) {
            errorMsg = decoded['detail'].toString();
          }
        } catch (_) {}
        throw Exception(errorMsg);
      }
    } catch (e) {
      debugPrint('ProjectService.removeProjectMember error: $e');
      rethrow;
    }
  }

  // ─── Project Tasks ───────────────────────────────────────────
  Future<List<ProjectTask>> fetchProjectTasks(String projectId) async {
    try {
      final token = await _getToken();
      if (token == null) return [];

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/tasks'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((j) => ProjectTask.fromMap(j, j['id'].toString())).toList();
      }
    } catch (e) {
      debugPrint('ProjectService.fetchProjectTasks error: $e');
    }
    return [];
  }

  Future<ProjectTask?> createProjectTask(String projectId, ProjectTask task) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/tasks'),
        headers: _authHeaders(token),
        body: jsonEncode(task.toCreateJson()),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return ProjectTask.fromMap(data, data['id'].toString());
      }
      throw Exception('Create task failed: ${response.statusCode} ${response.body}');
    } catch (e) {
      debugPrint('ProjectService.createProjectTask error: $e');
      rethrow;
    }
  }

  Future<ProjectTask?> updateTask(String taskId, Map<String, dynamic> data) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');

      final response = await http.patch(
        Uri.parse('${ApiConfig.baseUrl}/core/tasks/$taskId'),
        headers: _authHeaders(token),
        body: jsonEncode(data),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final resData = jsonDecode(response.body);
        return ProjectTask.fromMap(resData, resData['id'].toString());
      }
      throw Exception('Update task failed: ${response.statusCode} ${response.body}');
    } catch (e) {
      debugPrint('ProjectService.updateTask error: $e');
      rethrow;
    }
  }

  Future<void> deleteTask(String taskId) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');

      final response = await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/core/tasks/$taskId'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode != 200) {
        throw Exception('Delete task failed: ${response.statusCode} ${response.body}');
      }
    } catch (e) {
      debugPrint('ProjectService.deleteTask error: $e');
      rethrow;
    }
  }

  // ─── Activity Logs ───────────────────────────────────────────
  Future<List<ProjectActivityModel>> fetchProjectActivity(String projectId) async {
    try {
      final token = await _getToken();
      if (token == null) return [];

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/activity'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((j) => ProjectActivityModel.fromJson(j)).toList();
      }
    } catch (e) {
      debugPrint('ProjectService.fetchProjectActivity error: $e');
    }
    return [];
  }
}
