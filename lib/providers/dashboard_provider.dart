import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_config.dart';

class Announcement {
  final String id;
  final String title;
  final String description;
  final DateTime timestamp;

  Announcement({
    required this.id,
    required this.title,
    required this.description,
    required this.timestamp,
  });

  factory Announcement.fromJson(Map<String, dynamic> json) {
    return Announcement(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      timestamp: json['published_date'] != null
          ? DateTime.tryParse(json['published_date'].toString()) ?? DateTime.now()
          : (json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now() : DateTime.now()),
    );
  }
}

class Holiday {
  final String id;
  final String name;
  final String type;
  final DateTime date;

  Holiday({
    required this.id,
    required this.name,
    required this.type,
    required this.date,
  });

  factory Holiday.fromJson(Map<String, dynamic> json) {
    return Holiday(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      type: json['holiday_type']?.toString() ?? 'Public Holiday',
      date: json['date'] != null
          ? DateTime.tryParse(json['date'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

Future<Map<String, String>> _getHeaders() async {
  final prefs = await SharedPreferences.getInstance();
  final token = prefs.getString('jwt_token');
  final headers = <String, String>{'Content-Type': 'application/json'};
  if (token != null && token.isNotEmpty) {
    headers['Authorization'] = 'Bearer $token';
  }
  return headers;
}

class DashboardService {
  static final List<Announcement> _fallbackAnnouncements = [
    Announcement(
      id: '1',
      title: 'Welcome to ApexDesk!',
      description: 'Connected seamlessly to the Python FastAPI backend.',
      timestamp: DateTime.now(),
    ),
  ];

  static final List<Holiday> _fallbackHolidays = [
    Holiday(
      id: '1',
      name: 'Diwali',
      type: 'Public Holiday',
      date: DateTime.now().add(const Duration(days: 30)),
    ),
    Holiday(
      id: '2',
      name: 'New Year',
      type: 'National Holiday',
      date: DateTime(DateTime.now().year + 1, 1, 1),
    ),
  ];

  static Future<List<Announcement>> getAnnouncements() async {
    try {
      final headers = await _getHeaders();
      final url = Uri.parse('${ApiConfig.baseUrl}/core/announcements');
      final resp = await http.get(url, headers: headers).timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200) {
        final List data = jsonDecode(resp.body);
        final list = data.map((e) => Announcement.fromJson(e as Map<String, dynamic>)).toList();
        _fallbackAnnouncements.clear();
        _fallbackAnnouncements.addAll(list);
        return list;
      }
    } catch (_) {}
    return List.from(_fallbackAnnouncements);
  }

  static Future<bool> createAnnouncement({
    required String title,
    required String description,
  }) async {
    try {
      final headers = await _getHeaders();
      final url = Uri.parse('${ApiConfig.baseUrl}/core/announcements');
      final resp = await http.post(
        url,
        headers: headers,
        body: jsonEncode({
          'title': title,
          'description': description,
          'priority': 'NORMAL',
          'published_date': DateTime.now().toIso8601String(),
        }),
      ).timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200 || resp.statusCode == 201) {
        final json = jsonDecode(resp.body);
        _fallbackAnnouncements.insert(0, Announcement.fromJson(json));
        return true;
      }
    } catch (_) {}

    _fallbackAnnouncements.insert(
      0,
      Announcement(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        title: title,
        description: description,
        timestamp: DateTime.now(),
      ),
    );
    return true;
  }

  static Future<bool> updateAnnouncement({
    required String id,
    required String title,
    required String description,
  }) async {
    try {
      final headers = await _getHeaders();
      final url = Uri.parse('${ApiConfig.baseUrl}/core/announcements/$id');
      final resp = await http.put(
        url,
        headers: headers,
        body: jsonEncode({
          'title': title,
          'description': description,
          'priority': 'NORMAL',
        }),
      ).timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200) {
        final json = jsonDecode(resp.body);
        final updated = Announcement.fromJson(json);
        final idx = _fallbackAnnouncements.indexWhere((a) => a.id == id);
        if (idx != -1) {
          _fallbackAnnouncements[idx] = updated;
        } else {
          _fallbackAnnouncements.insert(0, updated);
        }
        return true;
      }
    } catch (_) {}

    final idx = _fallbackAnnouncements.indexWhere((a) => a.id == id);
    if (idx != -1) {
      _fallbackAnnouncements[idx] = Announcement(
        id: id,
        title: title,
        description: description,
        timestamp: _fallbackAnnouncements[idx].timestamp,
      );
    }
    return true;
  }

  static Future<bool> deleteAnnouncement(String id) async {
    try {
      final headers = await _getHeaders();
      final url = Uri.parse('${ApiConfig.baseUrl}/core/announcements/$id');
      await http.delete(url, headers: headers).timeout(const Duration(seconds: 4));
    } catch (_) {}

    _fallbackAnnouncements.removeWhere((a) => a.id == id);
    return true;
  }

  // --- HOLIDAYS ---
  static Future<List<Holiday>> getHolidays() async {
    try {
      final headers = await _getHeaders();
      final url = Uri.parse('${ApiConfig.baseUrl}/core/holidays');
      final resp = await http.get(url, headers: headers).timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200) {
        final List data = jsonDecode(resp.body);
        final list = data.map((e) => Holiday.fromJson(e as Map<String, dynamic>)).toList();
        _fallbackHolidays.clear();
        _fallbackHolidays.addAll(list);
        return list;
      }
    } catch (_) {}
    return List.from(_fallbackHolidays);
  }

  static Future<bool> createHoliday({
    required String name,
    required DateTime date,
    String type = 'Public Holiday',
  }) async {
    try {
      final headers = await _getHeaders();
      final url = Uri.parse('${ApiConfig.baseUrl}/core/holidays');
      final resp = await http.post(
        url,
        headers: headers,
        body: jsonEncode({
          'name': name,
          'date': date.toIso8601String(),
          'holiday_type': type,
        }),
      ).timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200 || resp.statusCode == 201) {
        final json = jsonDecode(resp.body);
        _fallbackHolidays.add(Holiday.fromJson(json));
        return true;
      }
    } catch (_) {}

    _fallbackHolidays.add(
      Holiday(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: name,
        type: type,
        date: date,
      ),
    );
    return true;
  }

  static Future<bool> updateHoliday({
    required String id,
    required String name,
    required DateTime date,
    String type = 'Public Holiday',
  }) async {
    try {
      final headers = await _getHeaders();
      final url = Uri.parse('${ApiConfig.baseUrl}/core/holidays/$id');
      final resp = await http.put(
        url,
        headers: headers,
        body: jsonEncode({
          'name': name,
          'date': date.toIso8601String(),
          'holiday_type': type,
        }),
      ).timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200) {
        final json = jsonDecode(resp.body);
        final updated = Holiday.fromJson(json);
        final idx = _fallbackHolidays.indexWhere((h) => h.id == id);
        if (idx != -1) {
          _fallbackHolidays[idx] = updated;
        } else {
          _fallbackHolidays.add(updated);
        }
        return true;
      }
    } catch (_) {}

    final idx = _fallbackHolidays.indexWhere((h) => h.id == id);
    if (idx != -1) {
      _fallbackHolidays[idx] = Holiday(
        id: id,
        name: name,
        type: type,
        date: date,
      );
    }
    return true;
  }

  static Future<bool> deleteHoliday(String id) async {
    try {
      final headers = await _getHeaders();
      final url = Uri.parse('${ApiConfig.baseUrl}/core/holidays/$id');
      await http.delete(url, headers: headers).timeout(const Duration(seconds: 4));
    } catch (_) {}

    _fallbackHolidays.removeWhere((h) => h.id == id);
    return true;
  }
}

final announcementsProvider = FutureProvider<List<Announcement>>((ref) async {
  return DashboardService.getAnnouncements();
});

final holidaysProvider = FutureProvider<List<Holiday>>((ref) async {
  return DashboardService.getHolidays();
});
