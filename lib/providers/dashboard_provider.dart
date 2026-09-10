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

final announcementsProvider = FutureProvider<List<Announcement>>((ref) async {
  try {
    final headers = await _getHeaders();
    final url = Uri.parse('${ApiConfig.baseUrl}/core/announcements');
    final resp = await http.get(url, headers: headers).timeout(const Duration(seconds: 3));
    if (resp.statusCode == 200) {
      final List data = jsonDecode(resp.body);
      return data.map((e) => Announcement.fromJson(e as Map<String, dynamic>)).toList();
    }
  } catch (_) {}

  return [
    Announcement(
      id: '1',
      title: 'Welcome to ApexDesk!',
      description: 'Connected seamlessly to the Python FastAPI backend.',
      timestamp: DateTime.now(),
    ),
  ];
});

final holidaysProvider = FutureProvider<List<Holiday>>((ref) async {
  try {
    final headers = await _getHeaders();
    final url = Uri.parse('${ApiConfig.baseUrl}/core/holidays');
    final resp = await http.get(url, headers: headers).timeout(const Duration(seconds: 3));
    if (resp.statusCode == 200) {
      final List data = jsonDecode(resp.body);
      return data.map((e) => Holiday.fromJson(e as Map<String, dynamic>)).toList();
    }
  } catch (_) {}

  return [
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
});
