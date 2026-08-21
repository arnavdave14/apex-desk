import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/attendance_model.dart';
import '../models/attendance_analytics_model.dart';
import 'api_config.dart';
import 'auth_service.dart';

class AttendanceService {
  final _todayAttendanceController =
      StreamController<AttendanceRecord?>.broadcast();

  // Fetch Central Attendance Dashboard for Logged In Employee
  Future<AttendanceDashboardData?> getAttendanceDashboard([String? month]) async {
    final token = await _getToken();
    if (token == null) return null;

    try {
      final uri = month != null && month.isNotEmpty
          ? Uri.parse('${ApiConfig.baseUrl}/attendance/dashboard?month=$month')
          : Uri.parse('${ApiConfig.baseUrl}/attendance/dashboard');

      final response = await http.get(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return AttendanceDashboardData.fromJson(data);
        }
      } else {
        debugPrint("Dashboard API error (${response.statusCode}): ${response.body}");
      }
      return null;
    } catch (e) {
      debugPrint("Error fetching attendance dashboard: $e");
      return null;
    }
  }

  // Fetch Attendance for Logged In Employee
  Future<List<AttendanceRecord>> getMyAttendance() async {
    final token = await _getToken();
    if (token == null) return [];

    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/attendance/me'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['records'] != null) {
          final records = (data['records'] as List).map((r) {
            return AttendanceRecord(
              id: r['id'].toString(),
              userId: r['employee_id'] ?? '',
              date: DateTime.parse(r['attendance_date']),
              clockInTime: r['punch_in'] != null ? DateTime.parse(r['punch_in']) : null,
              clockOutTime: r['punch_out'] != null ? DateTime.parse(r['punch_out']) : null,
              status: 'Present',
              workingHours: _parseWorkingHours(r['working_hours']),
              lateMinutes: 0,
              overtimeMinutes: 0,
              breakDuration: Duration.zero,
              createdAt: r['punch_in'] != null ? DateTime.parse(r['punch_in']) : DateTime.now(),
            );
          }).toList();
          return records;
        }
      }
      return [];
    } catch (e) {
      debugPrint("Error fetching attendance from API: $e");
      return [];
    }
  }

  // Admin: Fetch Attendance for Specific Employee with optional filtering
  Future<List<AttendanceRecord>> getEmployeeAttendance(
    String employeeId, {
    String? month,
    String? status,
    String? search,
  }) async {
    final token = await _getToken();
    if (token == null) return [];

    try {
      final queryParams = <String, String>{'employee_id': employeeId};
      if (month != null && month.isNotEmpty) queryParams['month'] = month;
      if (status != null && status.isNotEmpty && status.toUpperCase() != 'ALL') {
        queryParams['status'] = status;
      }
      if (search != null && search.isNotEmpty) queryParams['search'] = search;

      final uri = Uri.parse('${ApiConfig.baseUrl}/attendance').replace(queryParameters: queryParams);
      final response = await http.get(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['records'] != null) {
          return (data['records'] as List).map((r) {
            return AttendanceRecord(
              id: r['id'].toString(),
              userId: r['employee_id'] ?? '',
              date: DateTime.parse(r['attendance_date']),
              clockInTime: r['punch_in'] != null ? DateTime.parse(r['punch_in']) : null,
              clockOutTime: r['punch_out'] != null ? DateTime.parse(r['punch_out']) : null,
              status: r['status'] ?? (r['punch_in'] != null ? 'Present' : 'Absent'),
              workingHours: _parseWorkingHours(r['working_hours']),
              lateMinutes: 0,
              overtimeMinutes: 0,
              breakDuration: Duration.zero,
              createdAt: r['punch_in'] != null ? DateTime.parse(r['punch_in']) : DateTime.now(),
            );
          }).toList();
        }
      }
      return [];
    } catch (e) {
      debugPrint("Error fetching employee attendance from API: $e");
      return [];
    }
  }

  // Admin: Fetch Attendance Analytics for Specific Employee & Month
  Future<EmployeeAttendanceAnalyticsModel> getEmployeeAttendanceAnalytics(
    String employeeId, {
    required String month,
  }) async {
    final token = await _getToken();
    if (token == null) {
      return EmployeeAttendanceAnalyticsModel.empty(employeeId: employeeId, month: month);
    }

    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/admin/employees/$employeeId/attendance/analytics?month=$month');
      final response = await http.get(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return EmployeeAttendanceAnalyticsModel.fromJson(data);
      } else {
        debugPrint("Analytics API Error (${response.statusCode}): ${response.body}");
        return EmployeeAttendanceAnalyticsModel.empty(employeeId: employeeId, month: month);
      }
    } catch (e) {
      debugPrint("Exception fetching employee attendance analytics: $e");
      return EmployeeAttendanceAnalyticsModel.empty(employeeId: employeeId, month: month);
    }
  }

  Duration _parseWorkingHours(String? workingHours) {
    if (workingHours == null) return Duration.zero;
    try {
      // Example: "08h 55m"
      final parts = workingHours.split(' ');
      int hours = 0;
      int minutes = 0;
      for (var p in parts) {
        if (p.endsWith('h')) {
          hours = int.tryParse(p.replaceAll('h', '')) ?? 0;
        } else if (p.endsWith('m')) {
          minutes = int.tryParse(p.replaceAll('m', '')) ?? 0;
        }
      }
      return Duration(hours: hours, minutes: minutes);
    } catch (_) {
      return Duration.zero;
    }
  }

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

  // Backend API calls for Clock-In and Clock-Out
  Future<String?> clockIn([String? userId]) async {
    final token = await _getToken();
    if (token == null) {
      debugPrint("ClockIn aborted: No JWT token found in storage");
      return "No active session found. Please login again.";
    }

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/attendance/punch-in'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        debugPrint("Punch In Success: ${response.body}");
        return null;
      } else {
        String msg = "Clock-in failed.";
        try {
          final data = jsonDecode(response.body);
          if (data['detail'] != null) {
            msg = data['detail'].toString();
          }
        } catch (_) {}
        debugPrint("Punch In Failed (${response.statusCode}): $msg");
        return msg;
      }
    } catch (e) {
      debugPrint("Punch In Exception: $e");
      return e.toString();
    }
  }

  Future<String?> clockOut([String? userId, Duration? additionalDuration]) async {
    final token = await _getToken();
    if (token == null) {
      debugPrint("ClockOut aborted: No JWT token found in storage");
      return "No active session found. Please login again.";
    }

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/attendance/punch-out'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        debugPrint("Punch Out Success: ${response.body}");
        return null;
      } else {
        String msg = "Clock-out failed.";
        try {
          final data = jsonDecode(response.body);
          if (data['detail'] != null) {
            msg = data['detail'].toString();
          }
        } catch (_) {}
        debugPrint("Punch Out Failed (${response.statusCode}): $msg");
        return msg;
      }
    } catch (e) {
      debugPrint("Punch Out Exception: $e");
      return e.toString();
    }
  }

  Future<void> startBreak(String userId, Duration additionalDuration) async {}
  Future<void> endBreak(String userId) async {}
  Stream<AttendanceRecord?> getTodayAttendance(String userId) {
    return _todayAttendanceController.stream;
  }
  Stream<List<AttendanceRecord>> watchAttendanceHistory(String userId, {int limit = 30}) async* {
    yield await getMyAttendance();
  }
}
