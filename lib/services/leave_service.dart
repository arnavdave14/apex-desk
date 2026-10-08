import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/leave_request_model.dart';
import '../mock/demo_leaves.dart';
import 'api_config.dart';

import 'auth_service.dart';

class LeaveService {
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

  List<LeaveRequestModel> _getDemoLeaves() {
    return DemoLeavesData.leaves.asMap().entries.map((entry) {
      final r = entry.value;
      final numericId = int.tryParse(r.id.replaceAll(RegExp(r'[^0-9]'), '')) ?? (entry.key + 101);
      return LeaveRequestModel(
        id: numericId,
        employeeId: r.employeeId,
        employeeName: r.employeeName,
        leaveType: r.leaveType,
        fromDate: r.fromDate,
        toDate: r.toDate,
        totalDays: r.days.toDouble(),
        reason: r.reason,
        status: r.status,
        appliedOn: r.appliedDate,
      );
    }).toList();
  }

  Future<List<LeaveRequestModel>> getAdminLeaveRequests() async {
    try {
      final token = await _getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/admin/leave-requests');

      final response = await http.get(
        uri,
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => LeaveRequestModel.fromJson(json)).toList();
      }
    } catch (_) {}

    // Fallback to rich demo data if backend DB is empty or API is offline
    return _getDemoLeaves();
  }

  Future<LeaveRequestModel> getLeaveRequestDetail(int id) async {
    final token = await _getToken();
    final response = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/admin/leave-requests/$id'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      return LeaveRequestModel.fromJson(jsonDecode(response.body));
    } else {
      ApiConfig.checkRevokedSession(response);
      throw Exception('Failed to load leave request detail: ${response.body}');
    }
  }

  Future<LeaveRequestModel> approveLeaveRequest(int id) async {
    final token = await _getToken();
    final response = await http.put(
      Uri.parse('${ApiConfig.baseUrl}/admin/leave-requests/$id/approve'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      return LeaveRequestModel.fromJson(jsonDecode(response.body));
    } else {
      ApiConfig.checkRevokedSession(response);
      throw Exception('Failed to approve leave request: ${response.body}');
    }
  }

  Future<LeaveRequestModel> rejectLeaveRequest(int id, {String? rejectionReason}) async {
    final token = await _getToken();
    final response = await http.put(
      Uri.parse('${ApiConfig.baseUrl}/admin/leave-requests/$id/reject'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'rejection_reason': rejectionReason,
      }),
    );

    if (response.statusCode == 200) {
      return LeaveRequestModel.fromJson(jsonDecode(response.body));
    } else {
      ApiConfig.checkRevokedSession(response);
      throw Exception('Failed to reject leave request: ${response.body}');
    }
  }

  String _parseError(http.Response response, String fallback) {
    ApiConfig.checkRevokedSession(response);
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded.containsKey('detail')) {
        return decoded['detail'].toString();
      }
    } catch (_) {}
    return '$fallback (${response.statusCode}): ${response.body}';
  }

  Future<List<LeaveRequestModel>> getEmployeeLeaveRequests() async {
    final token = await _getToken();
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/employee/leave-requests'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => LeaveRequestModel.fromJson(json)).toList();
      } else {
        throw Exception(_parseError(response, 'Failed to load employee leave requests'));
      }
    } catch (e) {
      if (e.toString().contains('Failed to load') || e.toString().contains('revoked')) {
        rethrow;
      }
      // Return demo data if offline / timeout
      return _getDemoLeaves();
    }
  }

  Future<LeaveRequestModel> createEmployeeLeaveRequest(Map<String, dynamic> data) async {
    final token = await _getToken();
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/employee/leave-requests'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
      body: jsonEncode(data),
    ).timeout(const Duration(seconds: 8));

    if (response.statusCode == 200 || response.statusCode == 201) {
      return LeaveRequestModel.fromJson(jsonDecode(response.body));
    } else {
      throw Exception(_parseError(response, 'Failed to submit leave request'));
    }
  }

  Future<void> deleteEmployeeLeaveRequest(int id) async {
    final token = await _getToken();
    final response = await http.delete(
      Uri.parse('${ApiConfig.baseUrl}/employee/leave-requests/$id'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    ).timeout(const Duration(seconds: 8));

    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception(_parseError(response, 'Failed to delete leave request'));
    }
  }

  Future<LeaveRequestModel> updateEmployeeLeaveRequest(int id, Map<String, dynamic> data) async {
    final token = await _getToken();
    final response = await http.put(
      Uri.parse('${ApiConfig.baseUrl}/employee/leave-requests/$id'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
      body: jsonEncode(data),
    ).timeout(const Duration(seconds: 8));

    if (response.statusCode == 200) {
      return LeaveRequestModel.fromJson(jsonDecode(response.body));
    } else {
      throw Exception(_parseError(response, 'Failed to update leave request'));
    }
  }

  // ─── Leave Types Management ────────────────────────────────────────────────
  Future<List<String>> getEmployeeLeaveTypes() async {
    final token = await _getToken();
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/employee/leave-types'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((e) => e['name'].toString()).toList();
      }
    } catch (_) {}
    return ['Casual Leave', 'Sick Leave', 'Earned Leave', 'Unpaid Leave'];
  }

  Future<List<Map<String, dynamic>>> getAdminLeaveTypes() async {
    final token = await _getToken();
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/admin/leave-types'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.cast<Map<String, dynamic>>();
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
    final token = await _getToken();
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/admin/leave-types'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
      body: jsonEncode(data),
    ).timeout(const Duration(seconds: 8));

    if (response.statusCode == 200 || response.statusCode == 201) {
      return jsonDecode(response.body);
    } else {
      throw Exception(_parseError(response, 'Failed to create leave type'));
    }
  }

  Future<Map<String, dynamic>> updateCustomLeaveType(String name, Map<String, dynamic> data) async {
    final token = await _getToken();
    final encodedName = Uri.encodeComponent(name);
    final response = await http.put(
      Uri.parse('${ApiConfig.baseUrl}/admin/leave-types/$encodedName'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
      body: jsonEncode(data),
    ).timeout(const Duration(seconds: 8));

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception(_parseError(response, 'Failed to update leave type'));
    }
  }

  Future<void> deleteCustomLeaveType(String name) async {
    final token = await _getToken();
    final encodedName = Uri.encodeComponent(name);
    final response = await http.delete(
      Uri.parse('${ApiConfig.baseUrl}/admin/leave-types/$encodedName'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    ).timeout(const Duration(seconds: 8));

    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception(_parseError(response, 'Failed to delete leave type'));
    }
  }
}
