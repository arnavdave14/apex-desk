import 'dart:convert';
import '../models/leave_request_model.dart';
import 'api_client.dart';

class LeaveService {
  final ApiClient _api = ApiClient.instance;

  Future<List<LeaveRequestModel>> getAdminLeaveRequests() async {
    try {
      final token = await _api.getToken();
      if (token == null) return [];
      final response = await _api.get(
        '/admin/leave-requests',
        timeout: const Duration(seconds: 4),
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => LeaveRequestModel.fromJson(json)).toList();
      }
    } catch (_) {}
    return [];
  }

  Future<LeaveRequestModel> getLeaveRequestDetail(int id) async {
    final response = await _api.get('/admin/leave-requests/$id');
    if (response.statusCode == 200) {
      return LeaveRequestModel.fromJson(jsonDecode(response.body));
    }
    throw Exception(ApiClient.extractError(response, fallback: 'Failed to load leave request detail'));
  }

  Future<LeaveRequestModel> approveLeaveRequest(int id) async {
    final response = await _api.put('/admin/leave-requests/$id/approve');
    if (response.statusCode == 200) {
      return LeaveRequestModel.fromJson(jsonDecode(response.body));
    }
    throw Exception(ApiClient.extractError(response, fallback: 'Failed to approve leave request'));
  }

  Future<LeaveRequestModel> rejectLeaveRequest(int id, {String? rejectionReason}) async {
    final response = await _api.put(
      '/admin/leave-requests/$id/reject',
      body: {'rejection_reason': rejectionReason},
    );
    if (response.statusCode == 200) {
      return LeaveRequestModel.fromJson(jsonDecode(response.body));
    }
    throw Exception(ApiClient.extractError(response, fallback: 'Failed to reject leave request'));
  }

  Future<List<LeaveRequestModel>> getEmployeeLeaveRequests() async {
    try {
      final token = await _api.getToken();
      if (token == null) return [];
      final response = await _api.get(
        '/employee/leave-requests',
        timeout: const Duration(seconds: 8),
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => LeaveRequestModel.fromJson(json)).toList();
      }
      throw Exception(ApiClient.extractError(response, fallback: 'Failed to load employee leave requests'));
    } catch (e) {
      if (e.toString().contains('Failed to load') || e.toString().contains('revoked')) {
        rethrow;
      }
      return [];
    }
  }

  Future<LeaveRequestModel> createEmployeeLeaveRequest(Map<String, dynamic> data) async {
    final response = await _api.post(
      '/employee/leave-requests',
      body: data,
      timeout: const Duration(seconds: 8),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return LeaveRequestModel.fromJson(jsonDecode(response.body));
    }
    throw Exception(ApiClient.extractError(response, fallback: 'Failed to submit leave request'));
  }

  Future<void> deleteEmployeeLeaveRequest(int id) async {
    final response = await _api.delete(
      '/employee/leave-requests/$id',
      timeout: const Duration(seconds: 8),
    );
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception(ApiClient.extractError(response, fallback: 'Failed to delete leave request'));
    }
  }

  Future<LeaveRequestModel> updateEmployeeLeaveRequest(int id, Map<String, dynamic> data) async {
    final response = await _api.put(
      '/employee/leave-requests/$id',
      body: data,
      timeout: const Duration(seconds: 8),
    );
    if (response.statusCode == 200) {
      return LeaveRequestModel.fromJson(jsonDecode(response.body));
    }
    throw Exception(ApiClient.extractError(response, fallback: 'Failed to update leave request'));
  }

  // ─── Leave Types Management ────────────────────────────────────────────────
  Future<List<String>> getEmployeeLeaveTypes() async {
    try {
      final token = await _api.getToken();
      if (token != null) {
        final response = await _api.get(
          '/employee/leave-types',
          timeout: const Duration(seconds: 5),
        );
        if (response.statusCode == 200) {
          final List<dynamic> data = jsonDecode(response.body);
          return data.map((e) => e['name'].toString()).toList();
        }
      }
    } catch (_) {}
    return ['Casual Leave', 'Sick Leave', 'Earned Leave', 'Unpaid Leave'];
  }

  Future<List<Map<String, dynamic>>> getAdminLeaveTypes() async {
    try {
      final token = await _api.getToken();
      if (token != null) {
        final response = await _api.get(
          '/admin/leave-types',
          timeout: const Duration(seconds: 5),
        );
        if (response.statusCode == 200) {
          final List<dynamic> data = jsonDecode(response.body);
          return data.cast<Map<String, dynamic>>();
        }
      }
    } catch (_) {}
    return [
      {"name": "Casual Leave", "code": "CL", "is_default": true, "is_active": true, "description": "Personal work, family work, short planned/unplanned leave."},
      {"name": "Sick Leave", "code": "SL", "is_default": true, "is_active": true, "description": "Illness, doctor visit, health-related reason."},
      {"name": "Earned Leave", "code": "EL", "is_default": true, "is_active": true, "description": "Planned longer leave, vacation, personal trip etc."},
      {"name": "Unpaid Leave", "code": "LWP", "is_default": true, "is_active": true, "description": "When the employee does not use/is not eligible for paid leave."}
    ];
  }

  Future<Map<String, dynamic>> createCustomLeaveType(Map<String, dynamic> data) async {
    final response = await _api.post(
      '/admin/leave-types',
      body: data,
      timeout: const Duration(seconds: 8),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return jsonDecode(response.body);
    }
    throw Exception(ApiClient.extractError(response, fallback: 'Failed to create leave type'));
  }

  Future<Map<String, dynamic>> updateCustomLeaveType(String name, Map<String, dynamic> data) async {
    final encodedName = Uri.encodeComponent(name);
    final response = await _api.put(
      '/admin/leave-types/$encodedName',
      body: data,
      timeout: const Duration(seconds: 8),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    throw Exception(ApiClient.extractError(response, fallback: 'Failed to update leave type'));
  }

  Future<void> deleteCustomLeaveType(String name) async {
    final encodedName = Uri.encodeComponent(name);
    final response = await _api.delete(
      '/admin/leave-types/$encodedName',
      timeout: const Duration(seconds: 8),
    );
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception(ApiClient.extractError(response, fallback: 'Failed to delete leave type'));
    }
  }
}
