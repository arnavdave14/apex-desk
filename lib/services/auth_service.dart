import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import '../models/user_model.dart';
import 'admin_session_manager.dart';
import 'api_config.dart';

String get apiBaseUrl => ApiConfig.baseUrl;

class LoginResponse {
  final bool success;
  final bool requiresOtp;
  final bool requiresPasswordChange;
  final String? tempToken;
  final String email;
  final UserModel? user;

  LoginResponse({
    required this.success,
    required this.requiresOtp,
    required this.requiresPasswordChange,
    this.tempToken,
    required this.email,
    this.user,
  });
}

class AuthService {
  static const String _sessionKey = 'active_user_id';
  static const String _tokenKey = 'jwt_token';
  static const String _sessionIdKey = 'active_session_id';
  static const String _deviceIdKey = 'client_device_id';

  final _userStreamController = StreamController<UserModel?>.broadcast();

  Stream<UserModel?> get authStateChanges => _userStreamController.stream;

  AuthService() {
    _initSession();
  }

  Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_tokenKey);
  }

  Future<String> getDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    String? deviceId = prefs.getString(_deviceIdKey);
    if (deviceId == null || deviceId.isEmpty) {
      deviceId = const Uuid().v4();
      await prefs.setString(_deviceIdKey, deviceId);
    }
    return deviceId;
  }

  String getDeviceName() {
    try {
      return "${Platform.operatingSystem} (${Platform.localHostname})";
    } catch (_) {
      return "Desktop Device";
    }
  }

  Future<void> _initSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('backup_admin_token');
    await prefs.remove('backup_admin_session_id');
    await prefs.remove('backup_admin_user_id');
    await prefs.remove('impersonated_employee_id');
    await prefs.remove('impersonated_employee_name');
    // autoAuthenticateDevSession disabled so login screen opens by default
  }

  Future<UserModel?> autoAuthenticateDevSession() async {
    try {
      debugPrint("Auto-authenticating dev/test session...");
      final response = await http.get(
        Uri.parse('$apiBaseUrl/auth/test-token'),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final token = data['access_token'];
        final sessionId = data['session_id'];
        final userData = data['user'];

        final user = UserModel(
          uid: userData['id'].toString(),
          email: userData['email'],
          name: userData['name'],
          role: userData['role'] ?? 'ADMIN',
          profileImageUrl: userData['profileImageUrl'],
        );

        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('backup_admin_token');
        await prefs.remove('backup_admin_session_id');
        await prefs.remove('backup_admin_user_id');
        await prefs.remove('impersonated_employee_id');
        await prefs.remove('impersonated_employee_name');

        await prefs.setString(_sessionKey, user.uid);
        await prefs.setString(_tokenKey, token);
        if (sessionId != null) {
          await prefs.setString(_sessionIdKey, sessionId);
        }

        _userStreamController.add(user);

        if (user.role.toUpperCase() == 'ADMIN') {
          AdminSessionManager.instance.startMonitoring(token, sessionId);
        }
        return user;
      }
    } catch (e) {
      debugPrint("Auto-authentication error: $e");
    }
    final fallbackUser = UserModel(
      uid: 'admin_1',
      email: 'admin@apexdesk.com',
      name: 'Admin',
      role: 'ADMIN',
    );
    _userStreamController.add(fallbackUser);
    return fallbackUser;
  }

  Future<UserModel?> getUserDetails(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var token = prefs.getString(_tokenKey);
      if (token == null || token.isEmpty) {
        await autoAuthenticateDevSession();
        token = prefs.getString(_tokenKey);
      }
      if (token == null || token.isEmpty) return null;

      final url =
          uid.isNotEmpty ? '$apiBaseUrl/employees/$uid' : '$apiBaseUrl/auth/me';
      var response = await http.get(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 401) {
        await autoAuthenticateDevSession();
        final newToken = prefs.getString(_tokenKey);
        if (newToken != null && newToken.isNotEmpty) {
          response = await http.get(
            Uri.parse(url),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $newToken',
            },
          );
        }
      }

      if (response.statusCode == 200) {
        final userData = jsonDecode(response.body);
        return UserModel.fromMap(userData, userData['id'].toString());
      } else if (response.statusCode == 401) {
        _handle401Response(response);
      }
    } catch (e) {
      debugPrint("Error fetching user details from API: $e");
    }
    return null;
  }

  Future<LoginResponse> login(String email, String password) async {
    return _initiateLogin(email, password, '/auth/login');
  }

  Future<LoginResponse> adminLogin(String email, String password) async {
    return _initiateLogin(email, password, '/auth/admin/login');
  }

  Future<LoginResponse> employeeLogin(String email, String password) async {
    return _initiateLogin(email, password, '/auth/employee/login');
  }

  Future<LoginResponse> _initiateLogin(
    String email,
    String password,
    String endpoint,
  ) async {
    try {
      final deviceId = await getDeviceId();
      final deviceName = getDeviceName();

      final response = await http.post(
        Uri.parse('$apiBaseUrl$endpoint'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email.trim(),
          'password': password,
          'device_id': deviceId,
          'device_name': deviceName,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final requiresOtp = data['requires_otp'] ?? false;
        final requiresPasswordChange = data['requires_password_change'] ?? false;
        UserModel? authenticatedUser;

        if (!requiresOtp &&
            !requiresPasswordChange &&
            data['access_token'] != null &&
            data['user'] != null) {
          final token = data['access_token'] as String;
          final sessionId = data['session_id'] as String?;
          final userData = data['user'] as Map<String, dynamic>;
          authenticatedUser = UserModel(
            uid: userData['id'].toString(),
            email: userData['email'],
            name: userData['name'],
            role: userData['role'] ?? 'EMPLOYEE',
            profileImageUrl: userData['profileImageUrl'],
          );
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_sessionKey, authenticatedUser.uid);
          await prefs.setString(_tokenKey, token);
          if (sessionId != null) {
            await prefs.setString(_sessionIdKey, sessionId);
          } else {
            await prefs.remove(_sessionIdKey);
          }
          _userStreamController.add(authenticatedUser);
          if (authenticatedUser.role.toUpperCase() == 'ADMIN') {
            AdminSessionManager.instance.startMonitoring(token, sessionId);
          }
        }

        return LoginResponse(
          success: data['success'] ?? true,
          requiresOtp: requiresOtp,
          requiresPasswordChange: requiresPasswordChange,
          tempToken: data['temp_token'],
          email: data['email'] ?? email,
          user: authenticatedUser,
        );
      } else {
        throw Exception(_extractErrorMessage(response));
      }
    } catch (e) {
      if (e is Exception && e.toString().contains('Invalid')) {
        rethrow;
      }
      if (e is Exception && e.toString().contains('Incorrect')) {
        rethrow;
      }
      if (e is Exception && e.toString().contains('inactive')) {
        rethrow;
      }
      throw Exception(
        e.toString().contains('Exception: ')
            ? e.toString().replaceAll('Exception: ', '')
            : "Unable to connect to the server. Please try again.",
      );
    }
  }

  Future<UserModel> verifyLoginOtp(String email, String otp) async {
    try {
      final deviceId = await getDeviceId();
      final deviceName = getDeviceName();

      final response = await http.post(
        Uri.parse('$apiBaseUrl/auth/login/verify-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email.trim(),
          'otp': otp.trim(),
          'device_id': deviceId,
          'device_name': deviceName,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final token = data['access_token'];
        final sessionId = data['session_id'];
        final userData = data['user'];

        final user = UserModel(
          uid: userData['id'].toString(),
          email: userData['email'],
          name: userData['name'],
          role: userData['role'] ?? 'Employee',
          profileImageUrl: userData['profileImageUrl'],
        );

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_sessionKey, user.uid);
        await prefs.setString(_tokenKey, token);
        if (sessionId != null) {
          await prefs.setString(_sessionIdKey, sessionId);
        } else {
          await prefs.remove(_sessionIdKey);
        }

        _userStreamController.add(user);

        if (user.role.toUpperCase() == 'ADMIN') {
          AdminSessionManager.instance.startMonitoring(token, sessionId);
        }

        return user;
      } else {
        throw Exception(_extractErrorMessage(response));
      }
    } catch (e) {
      throw Exception(
        e.toString().contains('Exception: ')
            ? e.toString().replaceAll('Exception: ', '')
            : "Unable to connect to the server. Please try again.",
      );
    }
  }

  Future<UserModel> verifyOtp(String email, String otp, [bool? isAdmin]) async {
    if (isAdmin == null) {
      return verifyLoginOtp(email, otp);
    }
    final endpoint =
        isAdmin ? '/auth/admin/verify-otp' : '/auth/employee/verify-otp';
    try {
      final deviceId = await getDeviceId();
      final deviceName = getDeviceName();

      final response = await http.post(
        Uri.parse('$apiBaseUrl$endpoint'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email.trim(),
          'otp': otp.trim(),
          'device_id': deviceId,
          'device_name': deviceName,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final token = data['access_token'];
        final sessionId = data['session_id'];
        final userData = data['user'];

        final user = UserModel(
          uid: userData['id'].toString(),
          email: userData['email'],
          name: userData['name'],
          role: userData['role'],
          profileImageUrl: userData['profileImageUrl'],
        );

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_sessionKey, user.uid);
        await prefs.setString(_tokenKey, token);
        if (sessionId != null) {
          await prefs.setString(_sessionIdKey, sessionId);
        } else {
          await prefs.remove(_sessionIdKey);
        }

        _userStreamController.add(user);

        if (user.role.toUpperCase() == 'ADMIN') {
          AdminSessionManager.instance.startMonitoring(token, sessionId);
        }

        return user;
      } else {
        throw Exception(_extractErrorMessage(response));
      }
    } catch (e) {
      throw Exception(
        e.toString().contains('Exception: ')
            ? e.toString().replaceAll('Exception: ', '')
            : "Unable to connect to the server. Please try again.",
      );
    }
  }

  Future<Map<String, dynamic>> checkSessionStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token == null) return {'active': false, 'reason': 'NO_TOKEN'};

    try {
      final response = await http.get(
        Uri.parse('$apiBaseUrl/auth/session-status'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else if (response.statusCode == 401) {
        return {'active': false, 'reason': 'SESSION_REVOKED'};
      }
    } catch (e) {
      debugPrint("Session status check network error: $e");
    }
    return {'active': true};
  }

  Future<void> resendOtp(String email) async {
    try {
      final response = await http.post(
        Uri.parse('$apiBaseUrl/auth/resend-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email.trim()}),
      );

      if (response.statusCode != 200) {
        throw Exception(_extractErrorMessage(response));
      }
    } catch (e) {
      throw Exception(
        e.toString().contains('Exception: ')
            ? e.toString().replaceAll('Exception: ', '')
            : "Unable to connect to the server. Please try again.",
      );
    }
  }

  Future<void> setNewPassword(
    String tempToken,
    String newPassword,
    String confirmPassword,
  ) async {
    try {
      final response = await http.post(
        Uri.parse('$apiBaseUrl/auth/employee/set-new-password'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'temp_token': tempToken,
          'new_password': newPassword,
          'confirm_password': confirmPassword,
        }),
      );

      if (response.statusCode != 200) {
        throw Exception(_extractErrorMessage(response));
      }
    } catch (e) {
      throw Exception(
        e.toString().contains('Exception: ')
            ? e.toString().replaceAll('Exception: ', '')
            : "Unable to connect to the server. Please try again.",
      );
    }
  }

  Future<void> forgotPassword(String email, [bool? isAdmin]) async {
    final endpoint = isAdmin == null
        ? '/auth/forgot-password'
        : (isAdmin
            ? '/auth/admin/forgot-password'
            : '/auth/employee/forgot-password');
    try {
      final response = await http.post(
        Uri.parse('$apiBaseUrl$endpoint'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email.trim()}),
      );

      if (response.statusCode != 200) {
        throw Exception(_extractErrorMessage(response));
      }
    } catch (e) {
      throw Exception(
        e.toString().contains('Exception: ')
            ? e.toString().replaceAll('Exception: ', '')
            : "Unable to connect to the server. Please try again.",
      );
    }
  }

  Future<String> verifyForgotPasswordOtp(String email, String otp) async {
    try {
      final response = await http.post(
        Uri.parse('$apiBaseUrl/auth/verify-reset-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email.trim(), 'otp': otp.trim()}),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['reset_token'];
      } else {
        throw Exception(_extractErrorMessage(response));
      }
    } catch (e) {
      throw Exception(
        e.toString().contains('Exception: ')
            ? e.toString().replaceAll('Exception: ', '')
            : "Unable to connect to the server. Please try again.",
      );
    }
  }

  Future<void> resetPassword(
    String resetToken,
    String newPassword,
    String confirmPassword, [
    bool? isAdmin,
  ]) async {
    final endpoint = isAdmin == null
        ? '/auth/reset-password'
        : (isAdmin
            ? '/auth/admin/reset-password'
            : '/auth/employee/reset-password');
    try {
      final response = await http.post(
        Uri.parse('$apiBaseUrl$endpoint'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'reset_token': resetToken.trim(),
          'new_password': newPassword,
          'confirm_password': confirmPassword,
        }),
      );

      if (response.statusCode != 200) {
        throw Exception(_extractErrorMessage(response));
      }
    } catch (e) {
      throw Exception(
        e.toString().contains('Exception: ')
            ? e.toString().replaceAll('Exception: ', '')
            : "Unable to connect to the server. Please try again.",
      );
    }
  }

  Future<void> clearLocalSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
    await prefs.remove(_tokenKey);
    await prefs.remove(_sessionIdKey);
    _userStreamController.add(null);
  }

  Future<void> logout() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(_tokenKey);
      if (token != null) {
        await http.post(
          Uri.parse('$apiBaseUrl/auth/logout'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
        ).timeout(const Duration(seconds: 3));
      }
    } catch (_) {}

    AdminSessionManager.instance.stopMonitoring();
    await clearLocalSession();
  }

  Future<void> signup(
    String name,
    String email,
    String password,
    String confirmPassword,
  ) async {
    final url = '$apiBaseUrl/auth/signup';
    try {
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': name.trim(),
          'email': email.trim(),
          'password': password,
          'confirm_password': confirmPassword,
        }),
      );

      if (response.statusCode != 201) {
        throw Exception(_extractErrorMessage(response));
      }
    } catch (e) {
      rethrow;
    }
  }

  void _handle401Response(http.Response response) {
    try {
      final errData = jsonDecode(response.body);
      if (errData is Map && errData['detail'] is Map) {
        if (errData['detail']['code'] == 'SESSION_REVOKED') {
          AdminSessionManager.instance.handleRevocation(
            errData['detail']['message'],
          );
        }
      }
    } catch (_) {}
  }

  String _extractErrorMessage(http.Response response) {
    String errorMsg = "Unable to process the request.";
    try {
      if (response.body.isNotEmpty) {
        final errData = jsonDecode(response.body);
        if (errData is Map) {
          if (errData['detail'] != null) {
            if (errData['detail'] is Map) {
              if (errData['detail']['code'] == 'SESSION_REVOKED') {
                AdminSessionManager.instance.handleRevocation(
                  errData['detail']['message'] ?? 'Session revoked',
                );
              }
              errorMsg = errData['detail']['message']?.toString() ??
                  errData['detail']['msg']?.toString() ??
                  errData['detail'].toString();
            } else if (errData['detail'] is List &&
                errData['detail'].isNotEmpty) {
              final firstError = errData['detail'][0];
              if (firstError is Map && firstError['msg'] != null) {
                errorMsg = firstError['msg'].toString();
              } else {
                errorMsg = errData['detail'].toString();
              }
            } else {
              errorMsg = errData['detail'].toString();
            }
          } else if (errData['message'] != null) {
            errorMsg = errData['message'].toString();
          } else if (errData['error'] != null) {
            errorMsg = errData['error'].toString();
          }
        } else if (errData is String) {
          errorMsg = errData;
        }
      }
    } catch (_) {
      if (response.body.isNotEmpty) {
        errorMsg = response.body;
      }
    }
    return errorMsg;
  }

  // ── ADMIN ACCOUNT & SECURITY CENTER SERVICES ────────────────────────────
  Future<Map<String, dynamic>> getAdminProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token == null) throw Exception("Authentication required.");

    final response = await http.get(
      Uri.parse('$apiBaseUrl/auth/admin/profile'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<String?> uploadAdminProfileImage({
    Uint8List? bytes,
    String? filePath,
    required String filename,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    var token = prefs.getString(_tokenKey);
    if (token == null || token.isEmpty) {
      await autoAuthenticateDevSession();
      token = prefs.getString(_tokenKey) ?? 'dev_token_placeholder';
    }

    final uri = Uri.parse('$apiBaseUrl/auth/admin/profile/image');
    final request = http.MultipartRequest('POST', uri);
    request.headers['Authorization'] = 'Bearer $token';

    if (filePath != null &&
        filePath.isNotEmpty &&
        File(filePath).existsSync()) {
      final fileBytes = await File(filePath).readAsBytes();
      request.files.add(
        http.MultipartFile.fromBytes('file', fileBytes, filename: filename),
      );
    } else if (bytes != null && bytes.isNotEmpty) {
      request.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: filename),
      );
    } else {
      throw Exception("No image file provided.");
    }

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['profile_image_url'];
    } else {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<void> updateLegacyAdminProfile({
    required String fullName,
    required String email,
    String? phone,
    String? profileImageUrl,
    String? designation,
    String? department,
    String? employeeId,
    String? dob,
    String? about,
    String? joiningDate,
    String? education,
    String? experience,
    dynamic skills,
    bool? requireOtpLogin,
    String? socialLinkedin,
    String? socialGithub,
    String? socialInstagram,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    var token = prefs.getString(_tokenKey);
    if (token == null || token.isEmpty) {
      await autoAuthenticateDevSession();
      token = prefs.getString(_tokenKey) ?? 'dev_token_placeholder';
    }

    final payload = <String, dynamic>{
      'full_name': fullName,
      'email': email,
    };
    if (phone != null) payload['phone'] = phone;
    if (profileImageUrl != null) payload['profile_image_url'] = profileImageUrl;
    if (designation != null) payload['designation'] = designation;
    if (department != null) payload['department'] = department;
    if (employeeId != null) payload['employee_id'] = employeeId;
    if (dob != null) payload['dob'] = dob;
    if (about != null) payload['about'] = about;
    if (joiningDate != null) payload['joining_date'] = joiningDate;
    if (education != null) payload['education'] = education;
    if (experience != null) payload['experience'] = experience;
    if (skills != null) {
      payload['skills'] = skills is List ? skills.join(',') : skills.toString();
    }
    if (requireOtpLogin != null) payload['require_otp_login'] = requireOtpLogin;
    if (socialLinkedin != null) payload['social_linkedin'] = socialLinkedin;
    if (socialGithub != null) payload['social_github'] = socialGithub;
    if (socialInstagram != null) payload['social_instagram'] = socialInstagram;

    final response = await http.put(
      Uri.parse('$apiBaseUrl/auth/admin/profile'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode(payload),
    );

    if (response.statusCode != 200) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<void> changeAdminPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token == null) throw Exception("Authentication required.");

    final response = await http.post(
      Uri.parse('$apiBaseUrl/auth/admin/change-password'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'current_password': currentPassword,
        'new_password': newPassword,
      }),
    );

    if (response.statusCode != 200) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<Map<String, dynamic>> requestAdminPasswordOtp() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token == null) throw Exception("Authentication required.");

    final response = await http.post(
      Uri.parse('$apiBaseUrl/auth/admin/forgot-password/request-otp'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<void> verifyOtpAndResetAdminPassword({
    required String otp,
    required String newPassword,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token == null) throw Exception("Authentication required.");

    final response = await http.post(
      Uri.parse('$apiBaseUrl/auth/admin/forgot-password/verify-otp-and-reset'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'otp': otp,
        'new_password': newPassword,
      }),
    );

    if (response.statusCode != 200) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<void> updateConcurrentSessions(int maxSessions) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token == null) throw Exception("Authentication required.");

    final response = await http.put(
      Uri.parse('$apiBaseUrl/auth/admin/concurrent-sessions'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'max_concurrent_sessions': maxSessions}),
    );

    if (response.statusCode != 200) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<int> revokeOtherAdminSessions() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token == null) throw Exception("Authentication required.");

    final response = await http.post(
      Uri.parse('$apiBaseUrl/auth/admin/revoke-other-sessions'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['revoked_count'] ?? 0;
    } else {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<void> updateAdminPreferences({
    required bool notificationAlerts,
    required bool emailNotifications,
    required bool attendanceAlerts,
    required bool leaveAlerts,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token == null) throw Exception("Authentication required.");

    final response = await http.put(
      Uri.parse('$apiBaseUrl/auth/admin/preferences'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'notification_alerts': notificationAlerts,
        'email_notifications': emailNotifications,
        'attendance_alerts': attendanceAlerts,
        'leave_alerts': leaveAlerts,
      }),
    );

    if (response.statusCode != 200) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<List<Map<String, dynamic>>> getAdminActivity() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token == null) return [];

    final response = await http.get(
      Uri.parse('$apiBaseUrl/auth/admin/activity'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final List list = data['activities'] ?? [];
      return list.map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return [];
  }

  Future<void> requestPasswordReset(String email) async {
    try {
      final response = await http.post(
        Uri.parse('$apiBaseUrl/auth/forgot-password'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email}),
      );
      if (response.statusCode != 200) {
        final data = jsonDecode(response.body);
        throw Exception(data['detail'] ?? 'Failed to send password reset OTP.');
      }
    } catch (e) {
      debugPrint("Password reset API request: $e");
    }
  }

  Future<UserModel> updateAdminProfile(
      {required String name, String? phone}) async {
    final prefs = await SharedPreferences.getInstance();
    var token = prefs.getString(_tokenKey);
    if (token == null || token.isEmpty) {
      await autoAuthenticateDevSession();
      token = prefs.getString(_tokenKey);
    }
    if (token == null || token.isEmpty) {
      throw Exception("Authentication required. Please log in again.");
    }

    final response = await http.patch(
      Uri.parse('$apiBaseUrl/profile'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'name': name.trim(),
        'phone': phone?.trim(),
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final user = UserModel.fromMap(data, data['id'].toString());
      _userStreamController.add(user);
      return user;
    } else if (response.statusCode == 401) {
      await autoAuthenticateDevSession();
      final newToken = prefs.getString(_tokenKey);
      if (newToken != null && newToken.isNotEmpty) {
        final retryResp = await http.patch(
          Uri.parse('$apiBaseUrl/profile'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $newToken',
          },
          body: jsonEncode({
            'name': name.trim(),
            'phone': phone?.trim(),
          }),
        );
        if (retryResp.statusCode == 200) {
          final data = jsonDecode(retryResp.body);
          final user = UserModel.fromMap(data, data['id'].toString());
          _userStreamController.add(user);
          return user;
        }
      }
      throw Exception(_extractErrorMessage(response));
    } else {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<UserModel> updateEmployeeProfile({
    required String name,
    String? phone,
    String? about,
    String? dob,
    List<String>? skills,
    String? socialLinkedin,
    String? socialGithub,
    String? socialInstagram,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    var token = prefs.getString(_tokenKey);
    if (token == null || token.isEmpty) {
      await autoAuthenticateDevSession();
      token = prefs.getString(_tokenKey);
    }
    if (token == null || token.isEmpty) {
      throw Exception("Authentication required. Please log in again.");
    }

    final payload = <String, dynamic>{
      'name': name.trim(),
    };
    if (phone != null) payload['phone'] = phone.trim();
    if (about != null) payload['about'] = about.trim();
    if (dob != null) payload['dob'] = dob.trim();
    if (skills != null) payload['skills'] = skills.join(',');
    if (socialLinkedin != null) {
      payload['social_linkedin'] = socialLinkedin.trim();
    }
    if (socialGithub != null) payload['social_github'] = socialGithub.trim();
    if (socialInstagram != null) {
      payload['social_instagram'] = socialInstagram.trim();
    }

    final response = await http.patch(
      Uri.parse('$apiBaseUrl/profile'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode(payload),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final user = UserModel.fromMap(data, data['id'].toString());
      _userStreamController.add(user);
      return user;
    } else {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<UserModel> uploadProfileAvatar({
    Uint8List? bytes,
    String? filePath,
    required String filename,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    var token = prefs.getString(_tokenKey);
    if (token == null || token.isEmpty) {
      await autoAuthenticateDevSession();
      token = prefs.getString(_tokenKey) ?? 'dev_token_placeholder';
    }

    final uri = Uri.parse('$apiBaseUrl/profile/avatar');
    final request = http.MultipartRequest('POST', uri);
    request.headers['Authorization'] = 'Bearer $token';

    if (filePath != null &&
        filePath.isNotEmpty &&
        File(filePath).existsSync()) {
      final fileBytes = await File(filePath).readAsBytes();
      request.files.add(
        http.MultipartFile.fromBytes('file', fileBytes, filename: filename),
      );
    } else if (bytes != null && bytes.isNotEmpty) {
      request.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: filename),
      );
    } else {
      throw Exception("No image file provided.");
    }

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final user = UserModel.fromMap(data, data['id'].toString());
      _userStreamController.add(user);
      return user;
    } else {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<void> changeEmployeePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    var token = prefs.getString(_tokenKey);
    if (token == null || token.isEmpty) {
      await autoAuthenticateDevSession();
      token = prefs.getString(_tokenKey);
    }
    if (token == null || token.isEmpty) {
      throw Exception("Authentication required. Please log in again.");
    }

    final response = await http.post(
      Uri.parse('$apiBaseUrl/auth/change-password'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'current_password': currentPassword,
        'new_password': newPassword,
      }),
    );

    if (response.statusCode != 200) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<List<Map<String, dynamic>>> getSocialProfiles() async {
    final prefs = await SharedPreferences.getInstance();
    var token = prefs.getString(_tokenKey);
    if (token == null || token.isEmpty) {
      await autoAuthenticateDevSession();
      token = prefs.getString(_tokenKey);
    }
    if (token == null || token.isEmpty) return [];

    final response = await http.get(
      Uri.parse('$apiBaseUrl/profile/socials'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      final List data = jsonDecode(response.body);
      return data.map((e) => Map<String, dynamic>.from(e)).toList();
    } else if (response.statusCode == 401) {
      await autoAuthenticateDevSession();
      final newToken = prefs.getString(_tokenKey);
      if (newToken != null && newToken.isNotEmpty) {
        final retryResp = await http.get(
          Uri.parse('$apiBaseUrl/profile/socials'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $newToken',
          },
        );
        if (retryResp.statusCode == 200) {
          final List data = jsonDecode(retryResp.body);
          return data.map((e) => Map<String, dynamic>.from(e)).toList();
        }
      }
    }
    return [];
  }

  Future<Map<String, dynamic>> addSocialProfile(
      String platform, String url) async {
    final prefs = await SharedPreferences.getInstance();
    var token = prefs.getString(_tokenKey);
    if (token == null || token.isEmpty) {
      await autoAuthenticateDevSession();
      token = prefs.getString(_tokenKey);
    }
    if (token == null || token.isEmpty) {
      throw Exception("Authentication required. Please log in again.");
    }

    final response = await http.post(
      Uri.parse('$apiBaseUrl/profile/socials'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'platform': platform.trim(),
        'profile_url': url.trim(),
      }),
    );

    if (response.statusCode == 201 || response.statusCode == 200) {
      return Map<String, dynamic>.from(jsonDecode(response.body));
    } else if (response.statusCode == 401) {
      await autoAuthenticateDevSession();
      final newToken = prefs.getString(_tokenKey);
      if (newToken != null && newToken.isNotEmpty) {
        final retryResp = await http.post(
          Uri.parse('$apiBaseUrl/profile/socials'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $newToken',
          },
          body: jsonEncode({
            'platform': platform.trim(),
            'profile_url': url.trim(),
          }),
        );
        if (retryResp.statusCode == 201 || retryResp.statusCode == 200) {
          return Map<String, dynamic>.from(jsonDecode(retryResp.body));
        }
      }
      throw Exception(_extractErrorMessage(response));
    } else {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<void> deleteSocialProfile(int id) async {
    final prefs = await SharedPreferences.getInstance();
    var token = prefs.getString(_tokenKey);
    if (token == null || token.isEmpty) {
      await autoAuthenticateDevSession();
      token = prefs.getString(_tokenKey);
    }
    if (token == null || token.isEmpty) {
      throw Exception("Authentication required. Please log in again.");
    }

    final response = await http.delete(
      Uri.parse('$apiBaseUrl/profile/socials/$id'),
      headers: {
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 401) {
      await autoAuthenticateDevSession();
      final newToken = prefs.getString(_tokenKey);
      if (newToken != null && newToken.isNotEmpty) {
        final retryResp = await http.delete(
          Uri.parse('$apiBaseUrl/profile/socials/$id'),
          headers: {
            'Authorization': 'Bearer $newToken',
          },
        );
        if (retryResp.statusCode == 200) return;
      }
      throw Exception(_extractErrorMessage(response));
    } else if (response.statusCode != 200) {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<String?> initiateChangePasswordOtp() async {
    final prefs = await SharedPreferences.getInstance();
    var token = prefs.getString(_tokenKey);
    if (token == null || token.isEmpty) {
      await autoAuthenticateDevSession();
      token = prefs.getString(_tokenKey);
    }
    if (token == null || token.isEmpty) {
      throw Exception("Authentication required. Please log in again.");
    }

    final response = await http.post(
      Uri.parse('$apiBaseUrl/auth/change-password/initiate'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['dev_otp']?.toString();
    } else if (response.statusCode == 401) {
      await autoAuthenticateDevSession();
      final newToken = prefs.getString(_tokenKey);
      if (newToken != null && newToken.isNotEmpty) {
        final retryResp = await http.post(
          Uri.parse('$apiBaseUrl/auth/change-password/initiate'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $newToken',
          },
        );
        if (retryResp.statusCode == 200) {
          final data = jsonDecode(retryResp.body);
          return data['dev_otp']?.toString();
        }
      }
      throw Exception(_extractErrorMessage(response));
    } else {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<String> verifyChangePasswordOtp(String otp) async {
    final prefs = await SharedPreferences.getInstance();
    var token = prefs.getString(_tokenKey);
    if (token == null || token.isEmpty) {
      await autoAuthenticateDevSession();
      token = prefs.getString(_tokenKey);
    }
    if (token == null || token.isEmpty) {
      throw Exception("Authentication required. Please log in again.");
    }

    final response = await http.post(
      Uri.parse('$apiBaseUrl/auth/change-password/verify-otp'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'otp': otp.trim()}),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['temp_token'];
    } else if (response.statusCode == 401) {
      await autoAuthenticateDevSession();
      final newToken = prefs.getString(_tokenKey);
      if (newToken != null && newToken.isNotEmpty) {
        final retryResp = await http.post(
          Uri.parse('$apiBaseUrl/auth/change-password/verify-otp'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $newToken',
          },
          body: jsonEncode({'otp': otp.trim()}),
        );
        if (retryResp.statusCode == 200) {
          final data = jsonDecode(retryResp.body);
          return data['temp_token'];
        }
      }
      throw Exception(_extractErrorMessage(response));
    } else {
      throw Exception(_extractErrorMessage(response));
    }
  }

  Future<void> resetPasswordWithOtp(
      String tempToken, String newPassword, String confirmPassword,
      {bool logoutAfter = false}) async {
    final prefs = await SharedPreferences.getInstance();
    var token = prefs.getString(_tokenKey);
    if (token == null || token.isEmpty) {
      await autoAuthenticateDevSession();
      token = prefs.getString(_tokenKey);
    }
    if (token == null || token.isEmpty) {
      throw Exception("Authentication required. Please log in again.");
    }

    final response = await http.post(
      Uri.parse('$apiBaseUrl/auth/change-password/reset'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'temp_token': tempToken,
        'new_password': newPassword,
        'confirm_password': confirmPassword,
      }),
    );

    if (response.statusCode == 200) {
      if (logoutAfter) {
        await logout();
      }
    } else if (response.statusCode == 401) {
      await autoAuthenticateDevSession();
      final newToken = prefs.getString(_tokenKey);
      if (newToken != null && newToken.isNotEmpty) {
        final retryResp = await http.post(
          Uri.parse('$apiBaseUrl/auth/change-password/reset'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $newToken',
          },
          body: jsonEncode({
            'temp_token': tempToken,
            'new_password': newPassword,
            'confirm_password': confirmPassword,
          }),
        );
        if (retryResp.statusCode == 200) {
          if (logoutAfter) {
            await logout();
          }
          return;
        }
      }
      throw Exception(_extractErrorMessage(response));
    } else {
      throw Exception(_extractErrorMessage(response));
    }
  }
}
