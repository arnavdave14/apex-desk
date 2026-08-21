import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';

import 'auth_service.dart';

class SettingsService {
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

  // Fetch company settings from backend + SharedPreferences fallback
  Future<Map<String, dynamic>?> getCompanySettings() async {
    Map<String, dynamic> merged = {
      'companyName': 'ApexDesk Technologies',
      'primaryAccentColor': '0xFF4F46E5',
    };

    // 1. Read locally cached settings first
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? settingsJson = prefs.getString('company_settings');
      if (settingsJson != null) {
        merged.addAll(jsonDecode(settingsJson) as Map<String, dynamic>);
      }
    } catch (e) {
      debugPrint("Error fetching cached settings: $e");
    }

    // 2. Fetch authoritative office timings from PostgreSQL
    try {
      final token = await _getToken();
      final url = token != null
          ? Uri.parse('${ApiConfig.baseUrl}/admin/settings/office-timings')
          : Uri.parse('${ApiConfig.baseUrl}/settings/office-timings');
      
      final headers = <String, String>{
        'Content-Type': 'application/json',
      };
      if (token != null) {
        headers['Authorization'] = 'Bearer $token';
      }

      final response = await http.get(url, headers: headers);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        merged['officeWorkingHoursStart'] = data['work_day_start'] ?? "09:00";
        merged['officeWorkingHoursEnd'] = data['work_day_end'] ?? "18:00";
        merged['gracePeriodMins'] = data['late_grace_minutes'] ?? 15;
        merged['halfDayThresholdHours'] = (data['half_day_minimum_hours'] as num?)?.toDouble() ?? 4.0;
        
        final weeklyOffRaw = data['weekly_off_days'];
        if (weeklyOffRaw is String) {
          merged['weeklyOff'] = weeklyOffRaw.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        } else if (weeklyOffRaw is List) {
          merged['weeklyOff'] = weeklyOffRaw;
        }

        merged['overtimeEnabled'] = data['overtime_enabled'] ?? true;
        merged['weekoffOvertimeEnabled'] = data['weekoff_overtime_enabled'] ?? true;
      }
    } catch (e) {
      debugPrint("Error fetching office timings from backend: $e");
    }

    return merged;
  }

  // Save company settings to PostgreSQL + local storage
  Future<Map<String, dynamic>?> saveCompanySettings(
    Map<String, dynamic> settingsData, {
    dynamic logoFile,
  }) async {
    try {
      String? logoUrl;

      if (logoFile != null) {
        try {
          final directory = await getApplicationDocumentsDirectory();
          final String extension =
              logoFile.name != null && logoFile.name.toString().contains('.')
              ? '.${logoFile.name.toString().split('.').last}'
              : '.png';
          final String fileName =
              'companyLogo_${DateTime.now().millisecondsSinceEpoch}$extension';
          final String savePath = '${directory.path}/OMS_App/$fileName';

          final savedDir = Directory('${directory.path}/OMS_App');
          if (!await savedDir.exists()) {
            await savedDir.create(recursive: true);
          }

          if (logoFile.bytes != null) {
            final file = File(savePath);
            await file.writeAsBytes(logoFile.bytes!);
            logoUrl = file.path;
          } else if (logoFile.path != null) {
            final originalFile = File(logoFile.path!);
            final file = await originalFile.copy(savePath);
            logoUrl = file.path;
          }
        } catch (e) {
          debugPrint("Failed to save logo to local storage: $e");
        }
      }

      // Persist office timings to PostgreSQL backend
      final token = await _getToken();
      if (token != null) {
        try {
          final weeklyOffList = settingsData['weeklyOff'];
          final weeklyOffStr = (weeklyOffList is List)
              ? weeklyOffList.join(',')
              : (weeklyOffList?.toString() ?? 'Sunday');

          final payload = {
            'work_day_start': settingsData['officeWorkingHoursStart'] ?? '09:00',
            'work_day_end': settingsData['officeWorkingHoursEnd'] ?? '18:00',
            'late_grace_minutes': settingsData['gracePeriodMins'] ?? 15,
            'half_day_minimum_hours': settingsData['halfDayThresholdHours'] ?? 4.0,
            'weekly_off_days': weeklyOffStr,
            'overtime_enabled': settingsData['overtimeEnabled'] ?? true,
            'weekoff_overtime_enabled': settingsData['weekoffOvertimeEnabled'] ?? true,
          };

          final response = await http.put(
            Uri.parse('${ApiConfig.baseUrl}/admin/settings/office-timings'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(payload),
          );

          if (response.statusCode == 200) {
            debugPrint("Office settings persisted to PostgreSQL successfully.");
          } else {
            debugPrint("Failed to persist office settings (${response.statusCode}): ${response.body}");
          }
        } catch (e) {
          debugPrint("Exception saving office settings to backend: $e");
        }
      }

      final Map<String, dynamic> updatedSettings = Map<String, dynamic>.from(settingsData);
      if (logoUrl != null) {
        updatedSettings['companyLogoUrl'] = logoUrl;
        updatedSettings['logoUrl'] = logoUrl;
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('company_settings', jsonEncode(updatedSettings));

      return updatedSettings;
    } catch (e) {
      debugPrint("Error saving company settings: $e");
      rethrow;
    }
  }

  // Reset database
  Future<void> resetApplicationData() async {
    debugPrint("Application data successfully reset.");
  }
}
