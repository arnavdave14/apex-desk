import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'admin_session_manager.dart';

class ApiConfig {
  static const String _storageKey = 'custom_server_base_url';
  static String? _cachedBaseUrl;

  /// Default AWS DuckDNS server URL: http://apexdesk.duckdns.org:7000
  /// Can be overridden at build time via --dart-define=API_BASE_URL=http://...
  static const String _defaultUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://apexdesk.duckdns.org:7000',
  );

  static Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_storageKey);
      if (saved != null && saved.trim().isNotEmpty) {
        _cachedBaseUrl = saved.trim().replaceAll(RegExp(r'/+$'), '');
      }
    } catch (_) {}
  }

  static String get baseUrl {
    if (_cachedBaseUrl != null && _cachedBaseUrl!.isNotEmpty) {
      return _cachedBaseUrl!;
    }
    if (!kIsWeb && Platform.isAndroid) {
      return 'http://10.0.2.2:7000';
    }
    return _defaultUrl;
  }

  static String get wsBaseUrl {
    final httpUrl = baseUrl;
    if (httpUrl.startsWith('https://')) {
      return httpUrl.replaceFirst('https://', 'wss://');
    } else if (httpUrl.startsWith('http://')) {
      return httpUrl.replaceFirst('http://', 'ws://');
    }
    return 'ws://$httpUrl';
  }

  static Future<void> setBaseUrl(String url) async {
    final cleaned = url.trim().replaceAll(RegExp(r'/+$'), '');
    _cachedBaseUrl = cleaned;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, cleaned);
    } catch (_) {}
  }

  static Future<void> resetToDefault() async {
    _cachedBaseUrl = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey);
    } catch (_) {}
  }

  /// Test connectivity to the given URL (or current baseUrl if omitted)
  static Future<bool> testConnection([String? targetUrl]) async {
    final raw = (targetUrl != null && targetUrl.trim().isNotEmpty)
        ? targetUrl.trim()
        : baseUrl;
    final testUrl = raw.replaceAll(RegExp(r'/+$'), '');

    try {
      final uri = Uri.parse('$testUrl/api/v1/health');
      final res = await http.get(uri).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) return true;
    } catch (_) {}

    try {
      final uri = Uri.parse('$testUrl/health');
      final res = await http.get(uri).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) return true;
    } catch (_) {}

    try {
      final uri = Uri.parse(testUrl);
      final res = await http.get(uri).timeout(const Duration(seconds: 4));
      return res.statusCode < 500;
    } catch (_) {
      return false;
    }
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
