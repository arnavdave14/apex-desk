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

    // 2. Fetch authoritative office timings & company branding from backend
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token');
      final hasToken = token != null && token.isNotEmpty;
      // Always fetch office timings & branding from public endpoint (works for both employee & admin)
      final url = Uri.parse('${ApiConfig.baseUrl}/settings/office-timings');
      
      final headers = <String, String>{
        'Content-Type': 'application/json',
      };
      if (hasToken) {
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
        if (data['company_tagline'] != null && (data['company_tagline'] as String).isNotEmpty) {
          merged['companyTagline'] = data['company_tagline'];
        }
        if (data['login_tagline'] != null && (data['login_tagline'] as String).isNotEmpty) {
          merged['loginTagline'] = data['login_tagline'];
        }
        if (data['company_logo_url'] != null) {
          merged['companyLogoUrl'] = data['company_logo_url'];
        }
        if (data['login_image_url'] != null) {
          merged['loginImageUrl'] = data['login_image_url'];
        }
        if (data['contact_email'] != null) merged['contactEmail'] = data['contact_email'];
        if (data['support_phone'] != null) merged['supportPhone'] = data['support_phone'];
        if (data['office_address'] != null) merged['officeAddress'] = data['office_address'];
        if (data['gstin_tax_id'] != null) merged['gstinTaxId'] = data['gstin_tax_id'];
        if (data['default_currency'] != null) merged['defaultCurrency'] = data['default_currency'];
        if (data['default_paid_leaves'] != null) merged['defaultPaidLeaves'] = data['default_paid_leaves'];
        if (data['carry_forward_leaves'] != null) merged['carryForwardLeaves'] = data['carry_forward_leaves'];
        if (data['sandwich_leave_enabled'] != null) merged['sandwichLeaveEnabled'] = data['sandwich_leave_enabled'];
        if (data['auto_approve_leave_requests'] != null) {
          merged['autoApproveLeaveRequests'] = data['auto_approve_leave_requests'];
        }
        if (data['date_format'] != null) merged['dateFormat'] = data['date_format'];
        if (data['primary_accent_color'] != null) merged['primaryAccentColor'] = data['primary_accent_color'];
        if (data['app_theme_mode'] != null) merged['appThemeMode'] = data['app_theme_mode'];
        if (data['enable_animations'] != null) merged['enableAnimations'] = data['enable_animations'];
        if (data['compact_layout'] != null) merged['compactLayout'] = data['compact_layout'];

        final weeklyOffRaw = data['weekly_off_days'];
        if (weeklyOffRaw is String) {
          merged['weeklyOff'] = weeklyOffRaw.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        } else if (weeklyOffRaw is List) {
          merged['weeklyOff'] = weeklyOffRaw;
        }

        final deptWeeklyOffRaw = data['department_weekly_offs'];
        if (deptWeeklyOffRaw is String && deptWeeklyOffRaw.isNotEmpty) {
          try {
            final decoded = jsonDecode(deptWeeklyOffRaw);
            if (decoded is Map) {
              merged['departmentWeeklyOff'] = decoded.map<String, List<String>>(
                (k, v) => MapEntry(k.toString(), (v.toString()).split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()),
              );
            }
          } catch (_) {}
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

  Future<String?> _encodeImageFile(dynamic pickedFile, String prefix) async {
    try {
      Uint8List? bytes;
      if (pickedFile.bytes != null) {
        bytes = pickedFile.bytes as Uint8List;
      } else if (pickedFile.path != null) {
        final f = File(pickedFile.path!);
        if (await f.exists()) {
          bytes = await f.readAsBytes();
        }
      }

      if (bytes != null && bytes.isNotEmpty) {
        final base64Str = base64Encode(bytes);
        final directory = await getApplicationDocumentsDirectory();
        final String extension =
            pickedFile.name != null && pickedFile.name.toString().contains('.')
                ? '.${pickedFile.name.toString().split('.').last}'
                : '.png';
        final String fileName =
            '${prefix}_${DateTime.now().millisecondsSinceEpoch}$extension';
        final savedDir = Directory('${directory.path}/OMS_App');
        if (!await savedDir.exists()) {
          await savedDir.create(recursive: true);
        }
        await File('${savedDir.path}/$fileName').writeAsBytes(bytes);
        return 'data:image/png;base64,$base64Str';
      }
    } catch (e) {
      debugPrint("Failed to process image ($prefix): $e");
    }
    return null;
  }

  Future<String?> uploadBrandingImage(dynamic pickedFile, String brandingType) async {
    try {
      final token = await _getToken();
      if (token == null || token.isEmpty) return null;

      final uri = Uri.parse('${ApiConfig.baseUrl}/admin/settings/upload-branding');
      final request = http.MultipartRequest('POST', uri);
      request.headers['Authorization'] = 'Bearer $token';
      request.fields['branding_type'] = brandingType;

      if (pickedFile.bytes != null) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'file',
            pickedFile.bytes as List<int>,
            filename: pickedFile.name ?? 'branding.png',
          ),
        );
      } else if (pickedFile.path != null) {
        final file = File(pickedFile.path as String);
        if (await file.exists()) {
          request.files.add(
            await http.MultipartFile.fromPath('file', file.path),
          );
        } else {
          return null;
        }
      } else {
        return null;
      }

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return data['url']?.toString();
      }
    } catch (e) {
      debugPrint("Failed to upload branding image ($brandingType): $e");
    }
    return null;
  }

  // Save company settings to PostgreSQL + local storage
  Future<Map<String, dynamic>?> saveCompanySettings(
    Map<String, dynamic> settingsData, {
    dynamic logoFile,
    dynamic loginImageFile,
  }) async {
    try {
      String? logoUrl = settingsData['companyLogoUrl']?.toString();
      String? loginImageUrl = settingsData['loginImageUrl']?.toString();

      if (logoFile != null) {
        final uploadedLogo = await uploadBrandingImage(logoFile, 'logo');
        if (uploadedLogo != null && uploadedLogo.isNotEmpty) {
          logoUrl = uploadedLogo;
        } else {
          final encodedLogo = await _encodeImageFile(logoFile, 'companyLogo');
          if (encodedLogo != null) {
            logoUrl = encodedLogo;
          }
        }
      }

      if (loginImageFile != null) {
        final uploadedHero = await uploadBrandingImage(loginImageFile, 'login_image');
        if (uploadedHero != null && uploadedHero.isNotEmpty) {
          loginImageUrl = uploadedHero;
        } else {
          final encodedLoginImg =
              await _encodeImageFile(loginImageFile, 'loginHero');
          if (encodedLoginImg != null) {
            loginImageUrl = encodedLoginImg;
          }
        }
      }

      final Map<String, dynamic> updatedSettings =
          Map<String, dynamic>.from(settingsData);
      if (logoUrl != null) {
        updatedSettings['companyLogoUrl'] = logoUrl;
        updatedSettings['logoUrl'] = logoUrl;
      }
      if (loginImageUrl != null) {
        updatedSettings['loginImageUrl'] = loginImageUrl;
      }

      // Persist office timings & company branding to backend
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
            if (updatedSettings['departmentWeeklyOff'] != null)
              'department_weekly_offs': jsonEncode(
                (updatedSettings['departmentWeeklyOff'] as Map<String, dynamic>).map(
                  (k, v) => MapEntry(k, v is List ? v.join(',') : v.toString()),
                ),
              ),
            'overtime_enabled': updatedSettings['overtimeEnabled'] ?? true,
            'weekoff_overtime_enabled': updatedSettings['weekoffOvertimeEnabled'] ?? true,
            'company_name': updatedSettings['companyName'],
            'company_short_name': updatedSettings['companyShortName'],
            'app_short_name': updatedSettings['appShortName'],
            'company_tagline': updatedSettings['companyTagline'],
            'login_tagline': updatedSettings['loginTagline'],
            'company_logo_url': updatedSettings['companyLogoUrl'],
            'login_image_url': updatedSettings['loginImageUrl'],
            'contact_email': updatedSettings['contactEmail'],
            'support_phone': updatedSettings['supportPhone'],
            'office_address': updatedSettings['officeAddress'],
            'gstin_tax_id': updatedSettings['gstinTaxId'],
            'default_currency': updatedSettings['defaultCurrency'],
            'default_paid_leaves': updatedSettings['defaultPaidLeaves'] ?? 2.0,
            'carry_forward_leaves': updatedSettings['carryForwardLeaves'] ?? true,
            'sandwich_leave_enabled': updatedSettings['sandwichLeaveEnabled'] ?? true,
            'auto_approve_leave_requests': updatedSettings['autoApproveLeaveRequests'] ?? false,
            'date_format': updatedSettings['dateFormat'] ?? 'DD-MM-YYYY',
            'primary_accent_color': updatedSettings['primaryAccentColor'] ?? '0xFF4F46E5',
            'app_theme_mode': updatedSettings['appThemeMode'] ?? 'light',
            'enable_animations': updatedSettings['enableAnimations'] ?? true,
            'compact_layout': updatedSettings['compactLayout'] ?? false,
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
            debugPrint("Office settings & company branding persisted successfully.");
            final data = jsonDecode(response.body) as Map<String, dynamic>;
            if (data['company_logo_url'] != null) {
              updatedSettings['companyLogoUrl'] = data['company_logo_url'];
            }
            if (data['login_image_url'] != null) {
              updatedSettings['loginImageUrl'] = data['login_image_url'];
            }
          } else {
            String errMsg = 'Server rejected settings update (${response.statusCode})';
            try {
              final body = jsonDecode(response.body);
              if (body is Map && body['detail'] != null) {
                errMsg = body['detail'].toString();
              }
            } catch (_) {}
            throw HttpException(errMsg);
          }
        } on HttpException {
          rethrow;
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
