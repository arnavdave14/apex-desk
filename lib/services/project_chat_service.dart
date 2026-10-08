import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/project_message_model.dart';
import '../services/api_config.dart';
import '../services/auth_service.dart';

class ProjectChatService {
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

  Map<String, String> _authHeaders(String token) => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      };

  // ─── Fetch Messages ──────────────────────────────────────────
  Future<List<ProjectMessageModel>> fetchMessages(
    int projectId, {
    int limit = 50,
    int? beforeId,
  }) async {
    try {
      final token = await _getToken();
      if (token == null) return [];

      var url = '${ApiConfig.baseUrl}/core/projects/$projectId/messages?limit=$limit';
      if (beforeId != null) {
        url += '&before_id=$beforeId';
      }

      final response = await http.get(
        Uri.parse(url),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final List<dynamic> list = jsonDecode(response.body);
        return list.map((j) => ProjectMessageModel.fromJson(j)).toList();
      }
    } catch (e) {
      debugPrint('ProjectChatService.fetchMessages error: $e');
    }
    return [];
  }

  // ─── Send Message ────────────────────────────────────────────
  Future<ProjectMessageModel?> sendMessage(
    int projectId,
    Map<String, dynamic> data,
  ) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/messages'),
        headers: _authHeaders(token),
        body: jsonEncode(data),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 201 || response.statusCode == 200) {
        return ProjectMessageModel.fromJson(jsonDecode(response.body));
      }
      throw Exception('Send failed: ${response.statusCode} ${response.body}');
    } catch (e) {
      debugPrint('ProjectChatService.sendMessage error: $e');
      rethrow;
    }
  }

  // ─── Edit Message ────────────────────────────────────────────
  Future<ProjectMessageModel?> editMessage(
    int projectId,
    int messageId,
    String newText,
  ) async {
    try {
      final token = await _getToken();
      if (token == null) return null;

      final response = await http.patch(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/messages/$messageId'),
        headers: _authHeaders(token),
        body: jsonEncode({'message': newText}),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        return ProjectMessageModel.fromJson(jsonDecode(response.body));
      }
    } catch (e) {
      debugPrint('ProjectChatService.editMessage error: $e');
    }
    return null;
  }

  // ─── Delete Message ──────────────────────────────────────────
  Future<bool> deleteMessage(int projectId, int messageId) async {
    try {
      final token = await _getToken();
      if (token == null) return false;

      final response = await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/messages/$messageId'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);

      return response.statusCode == 200;
    } catch (e) {
      debugPrint('ProjectChatService.deleteMessage error: $e');
      return false;
    }
  }

  // ─── Mark Messages Read ──────────────────────────────────────
  Future<int> markAsRead(int projectId, int lastMessageId) async {
    try {
      final token = await _getToken();
      if (token == null) return 0;

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/messages/read'),
        headers: _authHeaders(token),
        body: jsonEncode({'last_message_id': lastMessageId}),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return (data['unread_count'] as num?)?.toInt() ?? 0;
      }
    } catch (e) {
      debugPrint('ProjectChatService.markAsRead error: $e');
    }
    return 0;
  }

  // ─── Fetch Unread Count ──────────────────────────────────────
  Future<int> fetchUnreadCount(int projectId) async {
    try {
      final token = await _getToken();
      if (token == null) return 0;

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/messages/unread'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return (data['unread_count'] as num?)?.toInt() ?? 0;
      }
    } catch (e) {
      debugPrint('ProjectChatService.fetchUnreadCount error: $e');
    }
    return 0;
  }

  // ─── Upload Attachment ───────────────────────────────────────
  Future<Map<String, String>?> uploadAttachment(
    int projectId,
    String filePath,
    String originalFileName,
  ) async {
    try {
      final token = await _getToken();
      if (token == null) return null;

      final uri = Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/messages/upload');
      final request = http.MultipartRequest('POST', uri);
      request.headers['Authorization'] = 'Bearer $token';
      request.files.add(await http.MultipartFile.fromPath('file', filePath, filename: originalFileName));

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {
          'url': data['url']?.toString() ?? '',
          'filename': data['filename']?.toString() ?? originalFileName,
          'size': data['size']?.toString() ?? '',
        };
      }
    } catch (e) {
      debugPrint('ProjectChatService.uploadAttachment error: $e');
    }
    return null;
  }

  // ─── Connect Native WebSocket ────────────────────────────────
  Future<WebSocket?> connectWebSocket(
    int projectId, {
    required Function(Map<String, dynamic> data) onMessage,
    Function()? onDone,
    Function(dynamic error)? onError,
  }) async {
    try {
      final token = await _getToken();
      if (token == null) return null;

      final baseHttp = ApiConfig.baseUrl; // e.g. "http://127.0.0.1:8000"
      final wsBase = baseHttp.startsWith('https')
          ? baseHttp.replaceFirst('https', 'wss')
          : baseHttp.replaceFirst('http', 'ws');

      final wsUrl = '$wsBase/ws/projects/$projectId?token=$token';
      final socket = await WebSocket.connect(wsUrl).timeout(const Duration(seconds: 5));

      socket.listen(
        (event) {
          try {
            final data = jsonDecode(event.toString());
            onMessage(data);
          } catch (e) {
            debugPrint('ProjectChatService WebSocket parse error: $e');
          }
        },
        onDone: onDone,
        onError: onError,
        cancelOnError: false,
      );

      return socket;
    } catch (e) {
      debugPrint('ProjectChatService.connectWebSocket error: $e');
      return null;
    }
  }

  // ─── Toggle Reaction ─────────────────────────────────────────
  Future<Map<String, dynamic>?> toggleReaction(
    int projectId,
    int messageId,
    String reaction,
  ) async {
    try {
      final token = await _getToken();
      if (token == null) return null;

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/messages/$messageId/reactions'),
        headers: _authHeaders(token),
        body: jsonEncode({'reaction': reaction}),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
    } catch (e) {
      debugPrint('ProjectChatService.toggleReaction error: $e');
    }
    return null;
  }

  // ─── Toggle Pin ──────────────────────────────────────────────
  Future<ProjectMessageModel?> togglePin(
    int projectId,
    int messageId,
    bool isPinned,
  ) async {
    try {
      final token = await _getToken();
      if (token == null) return null;

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/messages/$messageId/pin'),
        headers: _authHeaders(token),
        body: jsonEncode({'is_pinned': isPinned}),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        return ProjectMessageModel.fromJson(jsonDecode(response.body));
      }
    } catch (e) {
      debugPrint('ProjectChatService.togglePin error: $e');
    }
    return null;
  }

  // ─── Fetch Pinned Messages ───────────────────────────────────
  Future<List<ProjectMessageModel>> fetchPinnedMessages(int projectId) async {
    try {
      final token = await _getToken();
      if (token == null) return [];

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/messages/pinned'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final List<dynamic> list = jsonDecode(response.body);
        return list.map((j) => ProjectMessageModel.fromJson(j)).toList();
      }
    } catch (e) {
      debugPrint('ProjectChatService.fetchPinnedMessages error: $e');
    }
    return [];
  }

  // ─── Search Messages ─────────────────────────────────────────
  Future<List<ProjectMessageModel>> searchMessages(
    int projectId,
    String query,
  ) async {
    try {
      final token = await _getToken();
      if (token == null) return [];

      final encoded = Uri.encodeComponent(query.trim());
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/projects/$projectId/messages/search?q=$encoded'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final List<dynamic> list = jsonDecode(response.body);
        return list.map((j) => ProjectMessageModel.fromJson(j)).toList();
      }
    } catch (e) {
      debugPrint('ProjectChatService.searchMessages error: $e');
    }
    return [];
  }
}
