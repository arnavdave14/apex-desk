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
  final String? dob;
  final String? about;
  final String? joiningDate;
  final String? profileImageUrl;
  final List<String> skills;
  final String? socialLinkedin;
  final String? socialGithub;
  final String? socialInstagram;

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
    this.dob,
    this.about,
    this.joiningDate,
    this.profileImageUrl,
    this.skills = const [],
    this.socialLinkedin,
    this.socialGithub,
    this.socialInstagram,
  });

  factory EmployeeSecurityModel.fromJson(Map<String, dynamic> json) {
    List<String> parsedSkills = [];
    if (json['skills'] != null) {
      if (json['skills'] is List) {
        parsedSkills = (json['skills'] as List).map((e) => e.toString()).toList();
      } else if (json['skills'] is String && (json['skills'] as String).isNotEmpty) {
        parsedSkills = (json['skills'] as String).split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      }
    }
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
      dob: json['dob'] ?? json['date_of_birth'] ?? json['dateOfBirth'],
      about: json['about'],
      joiningDate: json['joining_date'] ?? json['joiningDate'],
      profileImageUrl: json['profile_image_url'] ?? json['profileImageUrl'],
      skills: parsedSkills,
      socialLinkedin: json['social_linkedin'] ?? json['socialLinkedin'],
      socialGithub: json['social_github'] ?? json['socialGithub'],
      socialInstagram: json['social_instagram'] ?? json['socialInstagram'],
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
