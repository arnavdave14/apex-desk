import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../models/activity_log_model.dart';
import '../services/api_config.dart';
import '../services/auth_service.dart';

final activityLogProvider =
    StateNotifierProvider<ActivityLogNotifier, List<ActivityLogModel>>((ref) {
      return ActivityLogNotifier();
    });

class ActivityLogNotifier extends StateNotifier<List<ActivityLogModel>> {
  ActivityLogNotifier() : super([]) {
    _loadLogs();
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

  Future<void> _loadLogs() async {
    try {
      final token = await _getToken();
      if (token == null) return;

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/activity-logs'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        final logs = data.map((json) => ActivityLogModel.fromMap(json)).toList();
        logs.sort((a, b) => b.timestamp.compareTo(a.timestamp));
        state = logs;
      }
    } catch (e) {
      debugPrint("ActivityLogNotifier API error: $e");
    }
  }

  Future<void> addLog({
    required String module,
    required String description,
    required String performedBy,
  }) async {
    final tempId = const Uuid().v4();
    final newLog = ActivityLogModel(
      id: tempId,
      module: module,
      description: description,
      performedBy: performedBy,
      timestamp: DateTime.now(),
    );

    // Optimistic UI update
    state = [newLog, ...state];

    try {
      final token = await _getToken();
      if (token != null) {
        final response = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/core/activity-logs'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'module': module,
            'description': description,
            'performed_by': performedBy,
          }),
        );
        if (response.statusCode == 200 || response.statusCode == 201) {
          final Map<String, dynamic> data = jsonDecode(response.body);
          final persistedLog = ActivityLogModel.fromMap(data);
          // Reconcile optimistic log with persisted server record
          state = [
            persistedLog,
            ...state.where((l) => l.id != tempId),
          ];
        }
      }
    } catch (e) {
      debugPrint("Error adding activity log to API: $e");
    }
  }

  Future<void> refresh() => _loadLogs();
}
