import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';
import 'auth_service.dart';

/// Shared HTTP client for ApexDesk services and providers.
/// Centralizes JWT header injection, 401 session-revocation checks,
/// and consistent backend error message extraction.
class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  static const bool _allowDevAutoAuth =
      bool.fromEnvironment('DEV_AUTO_AUTH', defaultValue: false);

  Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    var token = prefs.getString('jwt_token');
    if ((token == null || token.isEmpty) && _allowDevAutoAuth) {
      await AuthService().autoAuthenticateDevSession();
      token = prefs.getString('jwt_token');
    }
    return (token != null && token.isNotEmpty) ? token : null;
  }

  Future<Map<String, String>> buildHeaders({
    bool includeAuth = true,
    Map<String, String>? extra,
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    if (includeAuth) {
      final token = await getToken();
      if (token != null) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    if (extra != null) headers.addAll(extra);
    return headers;
  }

  Uri _resolveUri(String pathOrUrl, [Map<String, dynamic>? queryParams]) {
    final base = pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')
        ? pathOrUrl
        : '${ApiConfig.baseUrl}${pathOrUrl.startsWith('/') ? pathOrUrl : '/$pathOrUrl'}';
    final uri = Uri.parse(base);
    if (queryParams == null || queryParams.isEmpty) return uri;
    final cleanParams = <String, String>{};
    queryParams.forEach((k, v) {
      if (v != null) cleanParams[k] = v.toString();
    });
    return uri.replace(
      queryParameters: {...uri.queryParameters, ...cleanParams},
    );
  }

  Future<http.Response> get(
    String path, {
    Map<String, dynamic>? queryParams,
    bool includeAuth = true,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final headers = await buildHeaders(includeAuth: includeAuth);
    final resp = await http
        .get(_resolveUri(path, queryParams), headers: headers)
        .timeout(timeout);
    ApiConfig.checkRevokedSession(resp);
    return resp;
  }

  Future<http.Response> post(
    String path, {
    Object? body,
    Map<String, dynamic>? queryParams,
    Map<String, String>? extraHeaders,
    bool includeAuth = true,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final headers = await buildHeaders(includeAuth: includeAuth, extra: extraHeaders);
    final resp = await http
        .post(
          _resolveUri(path, queryParams),
          headers: headers,
          body: body == null ? null : (body is String ? body : jsonEncode(body)),
        )
        .timeout(timeout);
    ApiConfig.checkRevokedSession(resp);
    return resp;
  }

  Future<http.Response> uploadBytes(
    String path,
    Uint8List fileBytes,
    String filename, {
    String fieldName = 'file',
  }) async {
    final token = await getToken();
    final request = http.MultipartRequest('POST', _resolveUri(path));
    if (token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    request.files.add(
      http.MultipartFile.fromBytes(fieldName, fileBytes, filename: filename),
    );
    final streamed = await request.send();
    final resp = await http.Response.fromStream(streamed);
    ApiConfig.checkRevokedSession(resp);
    return resp;
  }

  Future<http.Response> put(
    String path, {
    Object? body,
    bool includeAuth = true,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final headers = await buildHeaders(includeAuth: includeAuth);
    final resp = await http
        .put(
          _resolveUri(path),
          headers: headers,
          body: body == null ? null : (body is String ? body : jsonEncode(body)),
        )
        .timeout(timeout);
    ApiConfig.checkRevokedSession(resp);
    return resp;
  }

  Future<http.Response> patch(
    String path, {
    Object? body,
    bool includeAuth = true,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final headers = await buildHeaders(includeAuth: includeAuth);
    final resp = await http
        .patch(
          _resolveUri(path),
          headers: headers,
          body: body == null ? null : (body is String ? body : jsonEncode(body)),
        )
        .timeout(timeout);
    ApiConfig.checkRevokedSession(resp);
    return resp;
  }

  Future<http.Response> delete(
    String path, {
    bool includeAuth = true,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final headers = await buildHeaders(includeAuth: includeAuth);
    final resp = await http
        .delete(_resolveUri(path), headers: headers)
        .timeout(timeout);
    ApiConfig.checkRevokedSession(resp);
    return resp;
  }

  static String extractError(
    http.Response resp, {
    String fallback = 'Request failed',
  }) {
    try {
      final decoded = jsonDecode(resp.body);
      if (decoded is Map) {
        final detail = decoded['detail'] ?? decoded['message'] ?? decoded['error'];
        if (detail is Map && detail['message'] != null) {
          return detail['message'].toString();
        }
        if (detail != null) return detail.toString();
      }
    } catch (_) {}
    return '$fallback (${resp.statusCode})';
  }
}
