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
        final list = data.map((json) => LeaveRequestModel.fromJson(json)).toList();
        if (list.isNotEmpty) {
          return list;
        }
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

  Future<List<LeaveRequestModel>> getEmployeeLeaveRequests() async {
    final token = await _getToken();
    final response = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/employee/leave-requests'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      return data.map((json) => LeaveRequestModel.fromJson(json)).toList();
    } else {
      throw Exception('Failed to load employee leave requests: ${response.body}');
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
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      return LeaveRequestModel.fromJson(jsonDecode(response.body));
    } else {
      throw Exception('Failed to submit leave request: ${response.body}');
    }
  }
}
