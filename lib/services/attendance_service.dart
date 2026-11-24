import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/attendance_model.dart';
import '../models/attendance_analytics_model.dart';
import '../models/monthly_sheet_model.dart';
import 'api_config.dart';
import 'api_client.dart';
import 'auth_service.dart';

class AttendanceService {
  final _todayAttendanceController =
      StreamController<AttendanceRecord?>.broadcast();

  // Admin: Fetch Complete Monthly Attendance Sheet with real data
  Future<MonthlySheetResponse?> getMonthlySheet([String? month]) async {
    final token = await _getToken();
    if (token == null) return null;

    try {
      final uri = month != null && month.isNotEmpty
          ? Uri.parse('${ApiConfig.baseUrl}/attendance/monthly-sheet?month=$month')
          : Uri.parse('${ApiConfig.baseUrl}/attendance/monthly-sheet');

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
          return MonthlySheetResponse.fromJson(data);
        }
      } else {
        debugPrint("Monthly Sheet API error (${response.statusCode}): ${response.body}");
      }
      return null;
    } catch (e) {
      debugPrint("Error fetching monthly sheet: $e");
      return null;
    }
  }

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
  Future<String?> clockIn([String workMode = 'OFFICE']) async {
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
        body: jsonEncode({'work_mode': workMode}),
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

  Future<String?> clockOut([dynamic userIdOrSummary, Duration? additionalDuration, String? workSummary]) async {
    final token = await _getToken();
    if (token == null) {
      debugPrint("ClockOut aborted: No JWT token found in storage");
      return "No active session found. Please login again.";
    }

    String? summary = workSummary;
    if (summary == null && userIdOrSummary is String && userIdOrSummary.isNotEmpty) {
      summary = userIdOrSummary;
    }

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/attendance/punch-out'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          if (summary != null && summary.isNotEmpty) 'work_summary': summary,
        }),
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

  Future<String?> undoClockOut() async {
    final token = await _getToken();
    if (token == null) {
      debugPrint("UndoClockOut aborted: No JWT token found in storage");
      return "No active session found. Please login again.";
    }

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/attendance/undo-clock-out'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        debugPrint("Undo Clock Out Success: ${response.body}");
        return null;
      } else {
        String msg = "Failed to undo clock-out.";
        try {
          final data = jsonDecode(response.body);
          if (data['detail'] != null) {
            msg = data['detail'].toString();
          }
        } catch (_) {}
        debugPrint("Undo Clock Out Failed (${response.statusCode}): $msg");
        return msg;
      }
    } catch (e) {
      debugPrint("Undo Clock Out Exception: $e");
      return e.toString();
    }
  }

  Future<String?> startBreak([String breakType = 'GENERAL', dynamic unusedDuration]) async {
    final token = await _getToken();
    if (token == null) return "No active session found.";

    final cleanType = (breakType.isEmpty || breakType.startsWith('EMP') || breakType.startsWith('user_'))
        ? 'GENERAL'
        : breakType;

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/attendance/break-start'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'break_type': cleanType}),
      );

      if (response.statusCode == 200) {
        return null;
      } else {
        String msg = "Break start failed.";
        try {
          final data = jsonDecode(response.body);
          if (data['detail'] != null) msg = data['detail'].toString();
        } catch (_) {}
        return msg;
      }
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> endBreak([dynamic unused]) async {
    final token = await _getToken();
    if (token == null) return "No active session found.";

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/attendance/break-end'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        return null;
      } else {
        String msg = "Break end failed.";
        try {
          final data = jsonDecode(response.body);
          if (data['detail'] != null) msg = data['detail'].toString();
        } catch (_) {}
        return msg;
      }
    } catch (e) {
      return e.toString();
    }
  }

  String? _formatIsoDateTime(String dateStr, String? timeStr) {
    if (timeStr == null || timeStr.trim().isEmpty || timeStr == '--:--') return null;
    final direct = DateTime.tryParse(timeStr);
    if (direct != null) return direct.toIso8601String();

    final baseDate = DateTime.tryParse(dateStr) ?? DateTime.now();
    final clean = timeStr.trim().toUpperCase();

    final match = RegExp(r'^(\d{1,2}):(\d{2})(?:\s*([AP]M))?$').firstMatch(clean);
    if (match != null) {
      int h = int.parse(match.group(1)!);
      final m = int.parse(match.group(2)!);
      final ampm = match.group(3);

      if (ampm != null) {
        if (ampm == 'PM' && h < 12) h += 12;
        if (ampm == 'AM' && h == 12) h = 0;
      }
      final dt = DateTime(baseDate.year, baseDate.month, baseDate.day, h, m);
      return dt.toIso8601String();
    }
    return timeStr;
  }

  Future<String?> directAdminEditAttendance({
    required String employeeId,
    required String attendanceDate,
    String? punchIn,
    String? punchOut,
    String? status,
  }) async {
    final token = await _getToken();
    if (token == null) return "No active session found.";
    try {
      final response = await http.put(
        Uri.parse('${ApiConfig.baseUrl}/attendance/direct-edit'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'employee_id': employeeId,
          'attendance_date': attendanceDate,
          if (punchIn != null && punchIn.isNotEmpty) 'punch_in': punchIn,
          if (punchOut != null && punchOut.isNotEmpty) 'punch_out': punchOut,
          if (status != null && status.isNotEmpty) 'status': status,
        }),
      );
      if (response.statusCode == 200) {
        return null;
      } else {
        String msg = "Direct attendance update failed.";
        try {
          final data = jsonDecode(response.body);
          if (data['detail'] != null) msg = data['detail'].toString();
        } catch (_) {}
        return msg;
      }
    } catch (e) {
      return e.toString();
    }
  }

  // Regularization APIs
  Future<String?> submitRegularization({
    required String attendanceDate,
    String? requestedPunchIn,
    String? requestedPunchOut,
    required String reason,
  }) async {
    final token = await _getToken();
    if (token == null) return "No active session found.";

    final baseDate = DateTime.tryParse(attendanceDate) ?? DateTime.now();
    final isoDate = DateTime(baseDate.year, baseDate.month, baseDate.day).toIso8601String();
    final isoPunchIn = _formatIsoDateTime(attendanceDate, requestedPunchIn);
    final isoPunchOut = _formatIsoDateTime(attendanceDate, requestedPunchOut);

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/attendance/corrections'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'attendance_date': isoDate,
          'requested_punch_in': isoPunchIn,
          'requested_punch_out': isoPunchOut,
          'reason': reason.trim(),
        }),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        return null;
      } else {
        String msg = "Regularization submission failed.";
        try {
          final data = jsonDecode(response.body);
          if (data['detail'] != null) {
            if (data['detail'] is List) {
              msg = (data['detail'] as List).map((e) => e['msg'] ?? e.toString()).join(', ');
            } else {
              msg = data['detail'].toString();
            }
          }
        } catch (_) {}
        return msg;
      }
    } catch (e) {
      return e.toString();
    }
  }

  Future<List<AttendanceCorrectionModel>> getRegularizationRequests({
    String? status,
    String? employeeId,
  }) async {
    final token = await _getToken();
    if (token == null) return [];

    try {
      final queryParams = <String, String>{};
      if (status != null && status.isNotEmpty && status != 'ALL') {
        queryParams['status'] = status;
      }
      if (employeeId != null && employeeId.isNotEmpty) {
        queryParams['employee_id'] = employeeId;
      }

      final uri = Uri.parse('${ApiConfig.baseUrl}/attendance/corrections')
          .replace(queryParameters: queryParams.isNotEmpty ? queryParams : null);

      final response = await http.get(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['corrections'] != null) {
          return (data['corrections'] as List)
              .map((c) => AttendanceCorrectionModel.fromJson(c))
              .toList();
        }
      }
      return [];
    } catch (e) {
      debugPrint("Error fetching corrections: $e");
      return [];
    }
  }

  Future<String?> submitRegularizationRequest({
    required DateTime attendanceDate,
    DateTime? requestedPunchIn,
    DateTime? requestedPunchOut,
    required String reason,
  }) async {
    final token = await _getToken();
    if (token == null) return "No active session found.";

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/attendance/corrections'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'attendance_date': attendanceDate.toIso8601String(),
          if (requestedPunchIn != null) 'requested_punch_in': requestedPunchIn.toIso8601String(),
          if (requestedPunchOut != null) 'requested_punch_out': requestedPunchOut.toIso8601String(),
          'reason': reason.trim(),
        }),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        return null;
      } else {
        String msg = "Regularization request failed.";
        try {
          final data = jsonDecode(response.body);
          if (data['detail'] != null) msg = data['detail'].toString();
        } catch (_) {}
        return msg;
      }
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> reviewRegularizationRequest(
    int correctionId, {
    required String action,
    String? reviewNote,
  }) async {
    final token = await _getToken();
    if (token == null) return "No active session found.";

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/attendance/corrections/$correctionId/review'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'action': action,
          'review_note': reviewNote,
        }),
      );

      if (response.statusCode == 200) {
        return null;
      } else {
        String msg = "Correction review failed.";
        try {
          final data = jsonDecode(response.body);
          if (data['detail'] != null) msg = data['detail'].toString();
        } catch (_) {}
        return msg;
      }
    } catch (e) {
      return e.toString();
    }
  }

  Future<List<WfhRequestModel>> getWfhRequests({
    String? status,
    String? employeeId,
  }) async {
    final token = await _getToken();
    if (token == null) return [];

    try {
      final queryParams = <String, String>{};
      if (status != null && status.isNotEmpty && status != 'ALL') {
        queryParams['status'] = status;
      }
      if (employeeId != null && employeeId.isNotEmpty) {
        queryParams['employee_id'] = employeeId;
      }

      final uri = Uri.parse('${ApiConfig.baseUrl}/attendance/wfh-requests')
          .replace(queryParameters: queryParams.isNotEmpty ? queryParams : null);

      final response = await http.get(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['requests'] != null) {
          return (data['requests'] as List)
              .map((c) => WfhRequestModel.fromJson(c))
              .toList();
        }
      }
      return [];
    } catch (e) {
      debugPrint("Error fetching WFH requests: $e");
      return [];
    }
  }

  Future<String?> reviewWfhRequest(
    int attendanceId, {
    required String action,
    String? reviewNote,
  }) async {
    final token = await _getToken();
    if (token == null) return "No active session found.";

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/attendance/wfh-requests/$attendanceId/review'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'action': action,
          'review_note': reviewNote,
        }),
      );

      if (response.statusCode == 200) {
        return null;
      } else {
        String msg = "WFH review failed.";
        try {
          final data = jsonDecode(response.body);
          if (data['detail'] != null) msg = data['detail'].toString();
        } catch (_) {}
        return msg;
      }
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> deleteRegularizationRequest(int correctionId) async {
    final token = await _getToken();
    if (token == null) return "No active session found.";

    try {
      final response = await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/attendance/corrections/$correctionId'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        return null;
      } else {
        String msg = "Delete failed.";
        try {
          final data = jsonDecode(response.body);
          if (data['detail'] != null) msg = data['detail'].toString();
        } catch (_) {}
        return msg;
      }
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> deleteWfhRequest(int requestId) async {
    final token = await _getToken();
    if (token == null) return "No active session found.";

    try {
      final response = await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/attendance/wfh-requests/$requestId'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        return null;
      } else {
        String msg = "Delete failed.";
        try {
          final data = jsonDecode(response.body);
          if (data['detail'] != null) msg = data['detail'].toString();
        } catch (_) {}
        return msg;
      }
    } catch (e) {
      return e.toString();
    }
  }

  Stream<AttendanceRecord?> getTodayAttendance(String userId) {
    return _todayAttendanceController.stream;
  }
  Stream<List<AttendanceRecord>> watchAttendanceHistory(String userId, {int limit = 30}) async* {
    yield await getMyAttendance();
  }

  Future<EmployeeSalarySummaryResponse?> getEmployeeSalarySummary({
    int months = 6,
  }) async {
    try {
      final token = await ApiClient.instance.getToken();
      if (token == null) return null;
      final response = await ApiClient.instance.get(
        '/attendance/salary-summary',
        queryParams: {'months': months},
        timeout: const Duration(seconds: 8),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          return EmployeeSalarySummaryResponse.fromJson(data);
        }
      }
    } catch (e) {
      debugPrint('Error fetching salary summary: $e');
    }
    return null;
  }
}
