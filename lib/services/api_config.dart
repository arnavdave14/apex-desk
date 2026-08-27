import 'dart:convert';
import 'package:http/http.dart' as http;
import 'admin_session_manager.dart';

class ApiConfig {
  static const String baseUrl = 'https://apexdesk-api.onrender.com';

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
