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
    return [
      'Casual Leave',
      'Sick Leave',
      'Earned Leave',
      'Emergency Leave',
      'Unpaid Leave',
    ];
  }

  Future<Map<String, dynamic>?> getEmployeeLeaveBalance({
    required int year,
    required int month,
  }) async {
    try {
      final token = await _api.getToken();
      if (token == null) return null;
      final response = await _api.get(
        '/employee/leave-balance',
        queryParams: {'year': year, 'month': month},
        timeout: const Duration(seconds: 6),
      );
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
    } catch (_) {}
    return null;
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
      {"name": "Casual Leave", "code": "CL", "is_default": true, "is_active": true, "description": "Paid leave (No salary cut) — Personal work, family work, or short planned leave."},
      {"name": "Sick Leave", "code": "SL", "is_default": true, "is_active": true, "description": "Paid leave (No salary cut) — Illness, doctor visit, or health-related reason."},
      {"name": "Earned Leave", "code": "EL", "is_default": true, "is_active": true, "description": "Paid leave (No salary cut) — Leave earned from working days for planned vacations or longer time off."},
      {"name": "Emergency Leave", "code": "EML", "is_default": true, "is_active": true, "description": "Paid leave (No salary cut) — Urgent family, medical, or unforeseen emergency."},
      {"name": "Unpaid Leave", "code": "LWP", "is_default": true, "is_active": true, "description": "Unpaid (Salary deducted) — Leave Without Pay; daily rate is deducted per day in payroll."}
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

  Future<List<Map<String, dynamic>>> getAdminLeaveAdjustments({
    String? employeeId,
    int? year,
    int? month,
  }) async {
    final params = <String, String>{};
    if (employeeId != null && employeeId.isNotEmpty) params['employee_id'] = employeeId;
    if (year != null) params['year'] = year.toString();
    if (month != null) params['month'] = month.toString();
    final query = params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';
    final response = await _api.get(
      '/admin/leaves/adjustments$query',
      timeout: const Duration(seconds: 8),
    );
    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      return data.cast<Map<String, dynamic>>();
    }
    throw Exception(ApiClient.extractError(response, fallback: 'Failed to fetch leave adjustments'));
  }

  Future<Map<String, dynamic>> createAdminLeaveAdjustment({
    required String employeeId,
    required int year,
    required int month,
    required double days,
    required String reason,
  }) async {
    final response = await _api.post(
      '/admin/leaves/adjustments',
      body: {
        'employee_id': employeeId,
        'year': year,
        'month': month,
        'days': days,
        'reason': reason,
      },
      timeout: const Duration(seconds: 8),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return jsonDecode(response.body);
    }
    throw Exception(ApiClient.extractError(response, fallback: 'Failed to save leave adjustment'));
  }

  Future<void> deleteAdminLeaveAdjustment(String adjId) async {
    final encodedId = Uri.encodeComponent(adjId);
    final response = await _api.delete(
      '/admin/leaves/adjustments/$encodedId',
      timeout: const Duration(seconds: 8),
    );
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception(ApiClient.extractError(response, fallback: 'Failed to remove leave adjustment'));
    }
  }
}
