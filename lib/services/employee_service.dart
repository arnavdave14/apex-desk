import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/employees_provider.dart';
import '../mock/demo_employees.dart';
import 'auth_service.dart';
import 'api_config.dart';

class EmployeeService {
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

  Future<List<EmployeeModel>> getEmployees({bool isRetry = false}) async {
    try {
      final token = await _getToken();
      final response = await http.get(
        Uri.parse('$apiBaseUrl/employees'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        final list = data.map((json) => EmployeeModel.fromApi(json)).toList();
        if (list.isNotEmpty) {
          return list;
        }
      } else if (response.statusCode == 401 && !isRetry) {
        final authService = AuthService();
        await authService.autoAuthenticateDevSession();
        return getEmployees(isRetry: true);
      }
    } catch (e) {
      debugPrint('EmployeeService.getEmployees error: $e');
    }
    return DemoEmployeeData.employees;
  }

  Future<EmployeeModel> createEmployee(Map<String, dynamic> employeeData) async {
    final token = await _getToken();
    final response = await http.post(
      Uri.parse('$apiBaseUrl/employees'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
      body: jsonEncode(employeeData),
    );

    if (response.statusCode == 201) {
      final data = jsonDecode(response.body);
      return EmployeeModel.fromApi(data['employee']);
    } else {
      ApiConfig.checkRevokedSession(response);
      throw Exception('Failed to create employee: ${response.body}');
    }
  }

  Future<EmployeeModel> updateEmployee(String id, Map<String, dynamic> employeeData) async {
    final token = await _getToken();
    final response = await http.patch(
      Uri.parse('$apiBaseUrl/employees/$id'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
      body: jsonEncode(employeeData),
    );

    if (response.statusCode == 200) {
      return EmployeeModel.fromApi(jsonDecode(response.body));
    } else {
      ApiConfig.checkRevokedSession(response);
      throw Exception('Failed to update employee: ${response.body}');
    }
  }

  Future<void> deleteEmployee(String id) async {
    final token = await _getToken();
    final response = await http.delete(
      Uri.parse('$apiBaseUrl/employees/$id'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode != 200) {
      ApiConfig.checkRevokedSession(response);
      throw Exception('Failed to delete employee: ${response.body}');
    }
  }
}
