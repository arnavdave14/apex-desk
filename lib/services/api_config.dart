import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'admin_session_manager.dart';

class ApiConfig {
  static String get baseUrl {
    if (!kIsWeb && Platform.isAndroid) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  static void checkRevokedSession(http.Response response) {
    if (response.statusCode == 401) {
      try {
        final data = jsonDecode(response.body);
        if (data is Map && data['detail'] is Map) {
          if (data['detail']['code'] == 'SESSION_REVOKED') {
            AdminSessionManager.instance.handleRevocation(data['detail']['message']);
          }
        } else if (response.headers['www-authenticate']?.contains('SESSION_REVOKED') == true) {
          AdminSessionManager.instance.handleRevocation();
        }
      } catch (_) {}
    }
  }
}
