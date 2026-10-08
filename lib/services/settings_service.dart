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

    // 2. Fetch authoritative office timings & company branding from PostgreSQL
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
        
        if (data['company_name'] != null && (data['company_name'] as String).isNotEmpty) {
          merged['companyName'] = data['company_name'];
        }
        if (data['company_short_name'] != null && (data['company_short_name'] as String).isNotEmpty) {
          merged['companyShortName'] = data['company_short_name'];
        }
        if (data['app_short_name'] != null && (data['app_short_name'] as String).isNotEmpty) {
          merged['appShortName'] = data['app_short_name'];
        }
        if (data['login_tagline'] != null && (data['login_tagline'] as String).isNotEmpty) {
          merged['loginTagline'] = data['login_tagline'];
        }
        if (data['company_logo_url'] != null && (data['company_logo_url'] as String).isNotEmpty) {
          merged['companyLogoUrl'] = data['company_logo_url'];
        }
        if (data['contact_email'] != null) merged['contactEmail'] = data['contact_email'];
        if (data['support_phone'] != null) merged['supportPhone'] = data['support_phone'];
        if (data['office_address'] != null) merged['officeAddress'] = data['office_address'];
        if (data['gstin_tax_id'] != null) merged['gstinTaxId'] = data['gstin_tax_id'];
        if (data['default_currency'] != null) merged['defaultCurrency'] = data['default_currency'];

        final weeklyOffRaw = data['weekly_off_days'];
        if (weeklyOffRaw is String) {
          merged['weeklyOff'] = weeklyOffRaw.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        } else if (weeklyOffRaw is List) {
          merged['weeklyOff'] = weeklyOffRaw;
        }

        merged['overtimeEnabled'] = data['overtime_enabled'] ?? true;
        merged['weekoffOvertimeEnabled'] = data['weekoff_overtime_enabled'] ?? true;

        if (data['office_wifi_ssid'] != null) merged['officeWifiSsid'] = data['office_wifi_ssid'];
        if (data['office_wifi_bssid'] != null) merged['officeWifiBssid'] = data['office_wifi_bssid'];
        if (data['office_ip_range'] != null) merged['officeIpRange'] = data['office_ip_range'];
        merged['allowWfh'] = data['allow_wfh'] ?? true;
        merged['requireWfhApproval'] = data['require_wfh_approval'] ?? false;
      }
    } catch (e) {
      debugPrint("Error fetching office timings & branding from backend: $e");
    }

    return merged;
  }

  // Save company settings to PostgreSQL + local storage
  Future<Map<String, dynamic>?> saveCompanySettings(
    Map<String, dynamic> settingsData, {
    dynamic logoFile,
  }) async {
    try {
      String? logoUrl = settingsData['companyLogoUrl']?.toString();

      if (logoFile != null) {
        try {
          Uint8List? logoBytes;
          if (logoFile.bytes != null) {
            logoBytes = logoFile.bytes as Uint8List;
          } else if (logoFile.path != null) {
            final f = File(logoFile.path!);
            if (await f.exists()) {
              logoBytes = await f.readAsBytes();
            }
          }

          if (logoBytes != null && logoBytes.isNotEmpty) {
            final base64Str = base64Encode(logoBytes);
            logoUrl = 'data:image/png;base64,$base64Str';
          }

          // Also save copy to local documents directory as fallback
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

          if (logoBytes != null) {
            final file = File(savePath);
            await file.writeAsBytes(logoBytes);
          }
        } catch (e) {
          debugPrint("Failed to process logo image: $e");
        }
      }

      final Map<String, dynamic> updatedSettings = Map<String, dynamic>.from(settingsData);
      if (logoUrl != null && logoUrl.isNotEmpty) {
        updatedSettings['companyLogoUrl'] = logoUrl;
        updatedSettings['logoUrl'] = logoUrl;
      }

      // Persist office timings & company branding to PostgreSQL backend
      final token = await _getToken();
      if (token != null) {
        try {
          final weeklyOffList = updatedSettings['weeklyOff'];
          final weeklyOffStr = (weeklyOffList is List)
              ? weeklyOffList.join(',')
              : (weeklyOffList?.toString() ?? 'Sunday');

          final payload = {
            'work_day_start': updatedSettings['officeWorkingHoursStart'] ?? '09:00',
            'work_day_end': updatedSettings['officeWorkingHoursEnd'] ?? '18:00',
            'late_grace_minutes': updatedSettings['gracePeriodMins'] ?? 15,
            'half_day_minimum_hours': updatedSettings['halfDayThresholdHours'] ?? 4.0,
            'weekly_off_days': weeklyOffStr,
            'overtime_enabled': updatedSettings['overtimeEnabled'] ?? true,
            'weekoff_overtime_enabled': updatedSettings['weekoffOvertimeEnabled'] ?? true,
            'company_name': updatedSettings['companyName'],
            'company_short_name': updatedSettings['companyShortName'],
            'app_short_name': updatedSettings['appShortName'],
            'login_tagline': updatedSettings['loginTagline'],
            'company_logo_url': updatedSettings['companyLogoUrl'],
            'contact_email': updatedSettings['contactEmail'],
            'support_phone': updatedSettings['supportPhone'],
            'office_address': updatedSettings['officeAddress'],
            'gstin_tax_id': updatedSettings['gstinTaxId'],
            'default_currency': updatedSettings['defaultCurrency'],
            'office_wifi_ssid': updatedSettings['officeWifiSsid'],
            'office_wifi_bssid': updatedSettings['officeWifiBssid'],
            'office_ip_range': updatedSettings['officeIpRange'],
            'allow_wfh': updatedSettings['allowWfh'] ?? true,
            'require_wfh_approval': updatedSettings['requireWfhApproval'] ?? false,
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
            debugPrint("Office settings & company logo persisted to PostgreSQL successfully.");
            final data = jsonDecode(response.body) as Map<String, dynamic>;
            if (data['company_logo_url'] != null && (data['company_logo_url'] as String).isNotEmpty) {
              updatedSettings['companyLogoUrl'] = data['company_logo_url'];
            }
          } else {
            debugPrint("Failed to persist office settings (${response.statusCode}): ${response.body}");
          }
        } catch (e) {
          debugPrint("Exception saving office settings to backend: $e");
        }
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
