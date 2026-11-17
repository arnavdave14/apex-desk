import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../screens/admin/admin_employees_screen.dart';
import '../services/api_config.dart';
import '../services/websocket_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Models
// ─────────────────────────────────────────────────────────────────────────────

class ChatUser {
  final String id;
  final String name;
  final String role;
  final String department;
  final String empId;
  final String avatarInitials;
  final bool isOnline;
  final bool isAdminSupport;

  const ChatUser({
    required this.id,
    required this.name,
    required this.role,
    required this.department,
    required this.empId,
    required this.avatarInitials,
    this.isOnline = false,
    this.isAdminSupport = false,
  });

  factory ChatUser.fromJson(Map<String, dynamic> data) {
    final name = (data['name'] as String? ?? 'Unknown').trim();
    final initials = name.isEmpty
        ? '?'
        : name.split(' ').where((e) => e.isNotEmpty).take(2).map((e) => e[0].toUpperCase()).join();
    
    final role = data['role'] as String? ?? 'Employee';
    final roleLower = role.toLowerCase();
    final deptLower = (data['department'] as String? ?? 'General').toLowerCase();
    
    return ChatUser(
      id: data['id']?.toString() ?? '',
      name: name,
      role: role,
      department: data['department'] as String? ?? 'General',
      empId: data['empId'] as String? ?? '',
      avatarInitials: initials,
      isOnline: data['isOnline'] as bool? ?? false,
      isAdminSupport: roleLower.contains('admin') || deptLower.contains('admin'),
    );
  }
}

class ChatMessage {
  final String id;
  final String senderId;
  final String receiverId;
  final String text;
  final DateTime timestamp;
  final bool isRead;

  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.receiverId,
    required this.text,
    required this.timestamp,
    this.isRead = false,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> data) {
    return ChatMessage(
      id: data['id']?.toString() ?? '',
      senderId: data['senderId']?.toString() ?? '',
      receiverId: data['receiverId']?.toString() ?? '',
      text: data['text']?.toString() ?? '',
      timestamp: data['timestamp'] != null 
          ? DateTime.tryParse(data['timestamp'].toString()) ?? DateTime.now() 
          : DateTime.now(),
      isRead: data['isRead'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() => {
    'senderId': senderId,
    'receiverId': receiverId,
    'text': text,
    'timestamp': timestamp.toIso8601String(),
    'isRead': isRead,
  };
}

class RecentChat {
  final String conversationId;
  final String otherUserId;
  final String lastMessageText;
  final DateTime lastMessageAt;
  final int unreadCount;

  const RecentChat({
    required this.conversationId,
    required this.otherUserId,
    required this.lastMessageText,
    required this.lastMessageAt,
    this.unreadCount = 0,
  });

  factory RecentChat.fromJson(Map<String, dynamic> data) {
    return RecentChat(
      conversationId: data['conversationId']?.toString() ?? '',
      otherUserId: data['otherUserId']?.toString() ?? '',
      lastMessageText: data['lastMessageText']?.toString() ?? '',
      lastMessageAt: data['lastMessageAt'] != null 
          ? DateTime.tryParse(data['lastMessageAt'].toString()) ?? DateTime.now() 
          : DateTime.now(),
      unreadCount: data['unreadCount'] as int? ?? 0,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Providers
// ─────────────────────────────────────────────────────────────────────────────

// Base URL for Python API
String get _baseUrl => '${ApiConfig.baseUrl}/api';

/// All users 
final allUsersProvider = FutureProvider<List<ChatUser>>((ref) async {
  try {
    final response = await http.get(Uri.parse('$_baseUrl/users'));
    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      return data.map((json) => ChatUser.fromJson(json)).toList();
    }
  } catch (e) {
    debugPrint('Failed to load users from API: $e');
  }
  
  // Fallback to local state if API fails
  final employees = ref.read(employeesProvider);
  return employees.map((emp) {
    final initials = emp.name.trim().isNotEmpty
        ? emp.name.trim().split(' ').where((e) => e.isNotEmpty).take(2).map((e) => e[0].toUpperCase()).join()
        : '?';
    return ChatUser(
      id: emp.id,
      name: emp.name,
      role: emp.role,
      department: emp.department,
      empId: emp.id,
      avatarInitials: initials,
      isOnline: emp.status == 'Active',
      isAdminSupport: emp.department.toLowerCase().contains('admin') || emp.role.toLowerCase().contains('admin'),
    );
  }).toList();
});

/// Messages for a specific conversation
final messagesProvider = FutureProvider.family<List<ChatMessage>, String>((ref, conversationId) async {
  try {
    final response = await http.get(Uri.parse('$_baseUrl/chats/$conversationId/messages'));
    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      final msgs = data.map((json) => ChatMessage.fromJson(json)).toList();
      msgs.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      return msgs;
    }
  } catch (e) {
    debugPrint('Failed to load messages: $e');
  }
  return [];
});

/// Recent conversations
final recentChatsProvider = FutureProvider.family<List<RecentChat>, String>((ref, currentUserId) async {
  try {
    final response = await http.get(Uri.parse('$_baseUrl/chats/recent/$currentUserId'));
    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      final chats = data.map((json) => RecentChat.fromJson(json)).toList();
      chats.sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
      return chats;
    }
  } catch (e) {
    debugPrint('Failed to load recent chats: $e');
  }
  return [];
});

// ─────────────────────────────────────────────────────────────────────────────
// Chat Service (write operations)
// ─────────────────────────────────────────────────────────────────────────────

class ChatService {
  String getChatRoomId(String uid1, String uid2) {
    final sorted = [uid1, uid2]..sort();
    return '${sorted[0]}_${sorted[1]}';
  }

  Future<void> sendMessage({
    required String senderId,
    required String receiverId,
    required String text,
  }) async {
    final message = {
      'action': 'send_message',
      'senderId': senderId,
      'receiverId': receiverId,
      'text': text,
      'timestamp': DateTime.now().toIso8601String(),
    };
    
    // Send via WebSocket for real-time
    webSocketService.sendMessage(message);

    // Optional: Also post to REST API as a fallback/persistent store if backend doesn't save WS messages
    try {
      await http.post(
        Uri.parse('$_baseUrl/chats/messages'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(message),
      );
    } catch (e) {
      debugPrint('Failed to send message via REST: $e');
    }
  }

  Future<void> markAsRead({
    required String conversationId,
    required String currentUserId,
  }) async {
    try {
      await http.post(
        Uri.parse('$_baseUrl/chats/$conversationId/read'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'userId': currentUserId}),
      );
    } catch (e) {
      debugPrint('Failed to mark as read: $e');
    }
  }
}

final chatServiceProvider = Provider<ChatService>((ref) => ChatService());

Stream<List<RecentChat>> getRecentChatsStream(String currentUserId) async* {
  yield [];
  try {
    final response = await http.get(Uri.parse('$_baseUrl/chats/recent/$currentUserId'));
    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      final chats = data.map((json) => RecentChat.fromJson(json)).toList();
      chats.sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
      yield chats;
    }
  } catch (_) {}
}

Stream<List<ChatMessage>> getMessagesStream(String conversationId) async* {
  yield [];
  try {
    final response = await http.get(Uri.parse('$_baseUrl/chats/$conversationId/messages'));
    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      final msgs = data.map((json) => ChatMessage.fromJson(json)).toList();
      msgs.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      yield msgs;
    }
  } catch (_) {}
}
