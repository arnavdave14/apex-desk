import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../providers/employees_provider.dart';
import 'api_client.dart';

class EmployeeService {
  final ApiClient _api = ApiClient.instance;

  Future<List<EmployeeModel>> getEmployees() async {
    try {
      final token = await _api.getToken();
      if (token == null) return [];

      final response = await _api.get('/employees');
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => EmployeeModel.fromApi(json)).toList();
      }
    } catch (e) {
      debugPrint('EmployeeService.getEmployees error: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>> checkAvailability({
    String? employeeId,
    String? name,
    String? email,
    String? excludeId,
  }) async {
    try {
      final token = await _api.getToken();
      if (token == null) return {'available': true};

      final params = <String, dynamic>{};
      if (employeeId != null && employeeId.trim().isNotEmpty) {
        params['employee_id'] = employeeId.trim();
      }
      if (name != null && name.trim().isNotEmpty) {
        params['name'] = name.trim();
      }
      if (email != null && email.trim().isNotEmpty) {
        params['email'] = email.trim();
      }
      if (excludeId != null && int.tryParse(excludeId) != null) {
        params['exclude_id'] = int.parse(excludeId);
      }
      if (params.isEmpty || (params.length == 1 && params.containsKey('exclude_id'))) {
        return {'available': true};
      }

      final response = await _api.get(
        '/employees/check-availability',
        queryParams: params,
      );
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
    } catch (e) {
      debugPrint('EmployeeService.checkAvailability error: $e');
    }
    return {'available': true};
  }

  Future<EmployeeModel> createEmployee(Map<String, dynamic> employeeData) async {
    final response = await _api.post('/employees', body: employeeData);
    if (response.statusCode == 201) {
      final data = jsonDecode(response.body);
      return EmployeeModel.fromApi(data['employee']);
    }
    throw Exception(ApiClient.extractError(response, fallback: 'Failed to create employee'));
  }

  Future<EmployeeModel> updateEmployee(String id, Map<String, dynamic> employeeData) async {
    final response = await _api.patch('/employees/$id', body: employeeData);
    if (response.statusCode == 200) {
      return EmployeeModel.fromApi(jsonDecode(response.body));
    }
    throw Exception(ApiClient.extractError(response, fallback: 'Failed to update employee'));
  }

  Future<void> deleteEmployee(String id) async {
    final response = await _api.delete('/employees/$id');
    if (response.statusCode != 200) {
      throw Exception(ApiClient.extractError(response, fallback: 'Failed to delete employee'));
    }
  }
}
