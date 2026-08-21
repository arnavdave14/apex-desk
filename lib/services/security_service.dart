import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';
import 'auth_service.dart';

class EmployeeSecurityModel {
  final int id;
  final String employeeId;
  final String name;
  final String email;
  final String? department;
  final String? designation;
  final String status;
  final String passwordStatus;
  final DateTime? passwordUpdatedAt;
  final String? passwordChangedBy;
  final DateTime? lastLoginAt;
  final DateTime createdAt;

  EmployeeSecurityModel({
    required this.id,
    required this.employeeId,
    required this.name,
    required this.email,
    this.department,
    this.designation,
    required this.status,
    required this.passwordStatus,
    this.passwordUpdatedAt,
    this.passwordChangedBy,
    this.lastLoginAt,
    required this.createdAt,
  });

  factory EmployeeSecurityModel.fromJson(Map<String, dynamic> json) {
    return EmployeeSecurityModel(
      id: json['id'] ?? 0,
      employeeId: json['employee_id'] ?? '',
      name: json['name'] ?? '',
      email: json['email'] ?? '',
      department: json['department'],
      designation: json['designation'],
      status: json['status'] ?? 'Active',
      passwordStatus: json['password_status'] ?? 'SET',
      passwordUpdatedAt: json['password_updated_at'] != null
          ? DateTime.tryParse(json['password_updated_at'])
          : null,
      passwordChangedBy: json['password_changed_by'],
      lastLoginAt: json['last_login_at'] != null
          ? DateTime.tryParse(json['last_login_at'])
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'])
          : DateTime.now(),
    );
  }
}

class SecurityService {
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

  Future<Map<String, dynamic>> initiateAdminStepUp({String action = "SECURITY_ACCESS"}) async {
    final token = await _getToken();
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/admin/security/step-up/initiate'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'action': action}),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      ApiConfig.checkRevokedSession(response);
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<String> verifyAdminStepUp({
    required String otp,
    String action = "SECURITY_ACCESS",
  }) async {
    final token = await _getToken();
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/admin/security/step-up/verify'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'otp': otp.trim(),
        'action': action,
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['step_up_token'] ?? '';
    } else {
      ApiConfig.checkRevokedSession(response);
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<List<EmployeeSecurityModel>> getEmployeeSecuritySummary() async {
    final token = await _getToken();
    final response = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/admin/employees/security-summary'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      final List<dynamic> list = jsonDecode(response.body);
      return list.map((json) => EmployeeSecurityModel.fromJson(json)).toList();
    } else {
      ApiConfig.checkRevokedSession(response);
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<Map<String, dynamic>> impersonateEmployee({
    required String employeeId,
    String? stepUpToken,
  }) async {
    final token = await _getToken();
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    if (stepUpToken != null) {
      headers['X-Step-Up-Token'] = stepUpToken;
    }

    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/admin/employees/$employeeId/impersonate'),
      headers: headers,
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      ApiConfig.checkRevokedSession(response);
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<Map<String, dynamic>> getEmployeeAuditLogs(String employeeId) async {
    final token = await _getToken();
    final response = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/admin/employees/$employeeId/audit-logs'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      ApiConfig.checkRevokedSession(response);
      throw Exception(_extractErrorMessage(response));
    }
  }

  String _extractErrorMessage(http.Response response) {
    try {
      final err = jsonDecode(response.body);
      if (err['detail'] != null) {
        if (err['detail'] is Map) {
          return err['detail']['message'] ?? err['detail'].toString();
        }
        return err['detail'].toString();
      }
    } catch (_) {}
    return "Operation failed. (${response.statusCode})";
  }
}
