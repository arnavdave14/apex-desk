import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/personal_note_model.dart';
import 'api_config.dart';

class NoteService {
  Future<String?> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('jwt_token');
  }

  Map<String, String> _headers(String token) => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      };

  Future<List<PersonalNoteModel>> getNotes({
    String? category,
    String? search,
    bool hasReminderOnly = false,
  }) async {
    final token = await _getToken();
    if (token == null) return [];

    final queryParams = <String, String>{};
    if (category != null && category.isNotEmpty && category != 'All') {
      queryParams['category'] = category;
    }
    if (search != null && search.trim().isNotEmpty) {
      queryParams['search'] = search.trim();
    }
    if (hasReminderOnly) {
      queryParams['has_reminder_only'] = 'true';
    }

    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/notes')
          .replace(queryParameters: queryParams.isNotEmpty ? queryParams : null);
      final response = await http.get(uri, headers: _headers(token));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((j) => PersonalNoteModel.fromJson(j)).toList();
      } else {
        debugPrint("NoteService.getNotes failed: ${response.statusCode} -> ${response.body}");
        return [];
      }
    } catch (e) {
      debugPrint("NoteService.getNotes error: $e");
      return [];
    }
  }

  Future<PersonalNoteModel?> createNote(PersonalNoteModel note) async {
    final token = await _getToken();
    if (token == null) return null;

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/notes'),
        headers: _headers(token),
        body: jsonEncode(note.toJson()),
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        return PersonalNoteModel.fromJson(jsonDecode(response.body));
      } else {
        debugPrint("NoteService.createNote failed: ${response.statusCode} -> ${response.body}");
        return null;
      }
    } catch (e) {
      debugPrint("NoteService.createNote error: $e");
      return null;
    }
  }

  Future<PersonalNoteModel?> updateNote(PersonalNoteModel note) async {
    final token = await _getToken();
    if (token == null) return null;

    try {
      final response = await http.put(
        Uri.parse('${ApiConfig.baseUrl}/notes/${note.id}'),
        headers: _headers(token),
        body: jsonEncode(note.toJson()),
      );

      if (response.statusCode == 200) {
        return PersonalNoteModel.fromJson(jsonDecode(response.body));
      } else {
        debugPrint("NoteService.updateNote failed: ${response.statusCode} -> ${response.body}");
        return null;
      }
    } catch (e) {
      debugPrint("NoteService.updateNote error: $e");
      return null;
    }
  }

  Future<bool> deleteNote(int noteId) async {
    final token = await _getToken();
    if (token == null) return false;

    try {
      final response = await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/notes/$noteId'),
        headers: _headers(token),
      );

      return response.statusCode == 200;
    } catch (e) {
      debugPrint("NoteService.deleteNote error: $e");
      return false;
    }
  }

  Future<PersonalNoteModel?> dismissReminder(int noteId) async {
    final token = await _getToken();
    if (token == null) return null;

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/notes/$noteId/dismiss-reminder'),
        headers: _headers(token),
      );

      if (response.statusCode == 200) {
        return PersonalNoteModel.fromJson(jsonDecode(response.body));
      }
      return null;
    } catch (e) {
      debugPrint("NoteService.dismissReminder error: $e");
      return null;
    }
  }

  Future<PersonalNoteModel?> snoozeReminder(int noteId, {int minutes = 5}) async {
    final token = await _getToken();
    if (token == null) return null;

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/notes/$noteId/snooze-reminder?minutes=$minutes'),
        headers: _headers(token),
      );

      if (response.statusCode == 200) {
        return PersonalNoteModel.fromJson(jsonDecode(response.body));
      }
      return null;
    } catch (e) {
      debugPrint("NoteService.snoozeReminder error: $e");
      return null;
    }
  }

  Future<List<PersonalNoteModel>> getActiveReminders() async {
    final token = await _getToken();
    if (token == null) return [];

    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/notes/active-reminders'),
        headers: _headers(token),
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((j) => PersonalNoteModel.fromJson(j)).toList();
      }
      return [];
    } catch (e) {
      debugPrint("NoteService.getActiveReminders error: $e");
      return [];
    }
  }
}
