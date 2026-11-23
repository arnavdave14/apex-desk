import 'package:flutter/material.dart';

class PersonalNoteModel {
  final int id;
  final int userId;
  final String? employeeId;
  final String title;
  final String content;
  final String category; // 'General', 'Code', 'Rock Task', 'Meeting', 'Personal', 'Alarm'
  final String tags;
  final String colorHex;
  final bool isPinned;
  final bool isCode;
  final String codeLanguage;
  final bool hasReminder;
  final DateTime? reminderTime;
  final String? reminderTitle;
  final String reminderPriority; // 'High', 'Normal', 'Low'
  final bool isReminderDismissed;
  final DateTime createdAt;
  final DateTime updatedAt;

  PersonalNoteModel({
    required this.id,
    required this.userId,
    this.employeeId,
    required this.title,
    required this.content,
    this.category = 'General',
    this.tags = '',
    this.colorHex = '#6366F1',
    this.isPinned = false,
    this.isCode = false,
    this.codeLanguage = 'dart',
    this.hasReminder = false,
    this.reminderTime,
    this.reminderTitle,
    this.reminderPriority = 'Normal',
    this.isReminderDismissed = false,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isAlarmDue {
    if (!hasReminder || isReminderDismissed || reminderTime == null) return false;
    return DateTime.now().isAfter(reminderTime!);
  }

  bool get isSticky => category.toLowerCase() == 'sticky';

  Color get color {
    try {
      final hex = colorHex.replaceAll('#', '');
      return Color(int.parse('FF$hex', radix: 16));
    } catch (_) {
      return const Color(0xFF6366F1);
    }
  }

  factory PersonalNoteModel.fromJson(Map<String, dynamic> json) {
    return PersonalNoteModel(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id'].toString()) ?? 0,
      userId: json['user_id'] is int ? json['user_id'] : int.tryParse(json['user_id'].toString()) ?? 0,
      employeeId: json['employee_id']?.toString(),
      title: json['title'] ?? 'Untitled Note',
      content: json['content'] ?? '',
      category: json['category'] ?? 'General',
      tags: json['tags'] ?? '',
      colorHex: json['color_hex'] ?? '#6366F1',
      isPinned: json['is_pinned'] == true,
      isCode: json['is_code'] == true,
      codeLanguage: json['code_language'] ?? 'dart',
      hasReminder: json['has_reminder'] == true,
      reminderTime: json['reminder_time'] != null ? DateTime.tryParse(json['reminder_time'].toString())?.toLocal() : null,
      reminderTitle: json['reminder_title'],
      reminderPriority: json['reminder_priority'] ?? 'Normal',
      isReminderDismissed: json['is_reminder_dismissed'] == true,
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString())?.toLocal() ?? DateTime.now() : DateTime.now(),
      updatedAt: json['updated_at'] != null ? DateTime.tryParse(json['updated_at'].toString())?.toLocal() ?? DateTime.now() : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'content': content,
      'category': category,
      'tags': tags,
      'color_hex': colorHex,
      'is_pinned': isPinned,
      'is_code': isCode,
      'code_language': codeLanguage,
      'has_reminder': hasReminder,
      'reminder_time': reminderTime?.toUtc().toIso8601String(),
      'reminder_title': reminderTitle,
      'reminder_priority': reminderPriority,
      'is_reminder_dismissed': isReminderDismissed,
    };
  }

  PersonalNoteModel copyWith({
    int? id,
    int? userId,
    String? employeeId,
    String? title,
    String? content,
    String? category,
    String? tags,
    String? colorHex,
    bool? isPinned,
    bool? isCode,
    String? codeLanguage,
    bool? hasReminder,
    DateTime? reminderTime,
    String? reminderTitle,
    String? reminderPriority,
    bool? isReminderDismissed,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return PersonalNoteModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      employeeId: employeeId ?? this.employeeId,
      title: title ?? this.title,
      content: content ?? this.content,
      category: category ?? this.category,
      tags: tags ?? this.tags,
      colorHex: colorHex ?? this.colorHex,
      isPinned: isPinned ?? this.isPinned,
      isCode: isCode ?? this.isCode,
      codeLanguage: codeLanguage ?? this.codeLanguage,
      hasReminder: hasReminder ?? this.hasReminder,
      reminderTime: reminderTime ?? this.reminderTime,
      reminderTitle: reminderTitle ?? this.reminderTitle,
      reminderPriority: reminderPriority ?? this.reminderPriority,
      isReminderDismissed: isReminderDismissed ?? this.isReminderDismissed,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
