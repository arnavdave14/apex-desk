import '../utils/firebase_stub.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../screens/admin/admin_employees_screen.dart';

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

  factory ChatUser.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data();
    final name = (data['name'] as String? ?? 'Unknown').trim();
    final initials = name.isEmpty
        ? '?'
        : name
              .split(' ')
              .where((e) => e.isNotEmpty)
              .take(2)
              .map((e) => e[0].toUpperCase())
              .join();
    final role = data['role'] as String? ?? 'Employee';
    final roleLower = role.toLowerCase();
    final deptLower = (data['department'] as String? ?? 'General')
        .toLowerCase();
    return ChatUser(
      id: doc.id,
      name: name,
      role: role,
      department: data['department'] as String? ?? 'General',
      empId: data['empId'] as String? ?? doc.id,
      avatarInitials: initials,
      isOnline: data['isOnline'] as bool? ?? false,
      isAdminSupport:
          roleLower == 'admin' ||
          roleLower == 'system administrator' ||
          roleLower.contains('admin') ||
          deptLower.contains('admin'),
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

  factory ChatMessage.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data();
    return ChatMessage(
      id: doc.id,
      senderId: data['senderId'] as String? ?? '',
      receiverId: data['receiverId'] as String? ?? '',
      text: data['text'] as String? ?? '',
      timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      isRead: data['isRead'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() => {
    'senderId': senderId,
    'receiverId': receiverId,
    'text': text,
    'timestamp': Timestamp.fromDate(timestamp),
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
}

// ─────────────────────────────────────────────────────────────────────────────
// Helper
// ─────────────────────────────────────────────────────────────────────────────

/// Deterministic, order-independent conversation ID.
String getChatRoomId(String uid1, String uid2) {
  final sorted = [uid1, uid2]..sort();
  return '${sorted[0]}_${sorted[1]}';
}

// ─────────────────────────────────────────────────────────────────────────────
// Providers
// ─────────────────────────────────────────────────────────────────────────────

final _db = FirebaseFirestore.instance;

/// All users – derived dynamically from Employee Management state.
final allUsersProvider = StreamProvider<List<ChatUser>>((ref) {
  return _db.collection('users').snapshots().map((snap) {
    if (snap.docs.isEmpty) {
      final employees = ref.read(employeesProvider);
      return employees.map((emp) {
        final initials = emp.name.trim().isNotEmpty
            ? emp.name
                  .trim()
                  .split(' ')
                  .where((e) => e.isNotEmpty)
                  .take(2)
                  .map((e) => e[0].toUpperCase())
                  .join()
            : '?';
        return ChatUser(
          id: emp.id,
          name: emp.name,
          role: emp.role,
          department: emp.department,
          empId: emp.id,
          avatarInitials: initials,
          isOnline: emp.status == 'Active',
          isAdminSupport:
              emp.department.toLowerCase().contains('admin') ||
              emp.role.toLowerCase().contains('admin') ||
              emp.role.toLowerCase() == 'admin',
        );
      }).toList();
    }
    return snap.docs.map((doc) => ChatUser.fromFirestore(doc)).toList();
  });
});

/// Messages for a specific conversation, sorted locally in Dart to avoid complex index requirements.
final messagesStreamProvider = StreamProvider.family<List<ChatMessage>, String>(
  (ref, conversationId) {
    return _db
        .collection('chats')
        .doc(conversationId)
        .collection('messages')
        .snapshots()
        .map((snap) {
          final msgs = snap.docs.map(ChatMessage.fromFirestore).toList();
          msgs.sort((a, b) => a.timestamp.compareTo(b.timestamp));
          return msgs;
        });
  },
);

/// Recent conversations for the current user, sorted locally in Dart to avoid complex index requirements.
final recentChatsStreamProvider =
    StreamProvider.family<List<RecentChat>, String>((ref, currentUserId) {
      return _db
          .collection('chats')
          .where('participants', arrayContains: currentUserId)
          .snapshots()
          .map((snap) {
            final chats = snap.docs
                .map((doc) {
                  final data = doc.data();
                  final participants = List<String>.from(
                    data['participants'] ?? [],
                  );
                  final otherId = participants.firstWhere(
                    (p) => p != currentUserId,
                    orElse: () => '',
                  );
                  return RecentChat(
                    conversationId: doc.id,
                    otherUserId: otherId,
                    lastMessageText: data['lastMessageText'] as String? ?? '',
                    lastMessageAt:
                        (data['lastMessageAt'] as Timestamp?)?.toDate() ??
                        DateTime.now(),
                    unreadCount:
                        (data['unreadCount_$currentUserId'] as int?) ?? 0,
                  );
                })
                .where(
                  (chat) =>
                      chat.otherUserId.isNotEmpty &&
                      chat.otherUserId != currentUserId,
                )
                .toList();

            chats.sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
            return chats;
          });
    });

// Stream methods for StreamBuilder usage
Stream<List<RecentChat>> getRecentChatsStream(String currentUserId) {
  return _db
      .collection('chats')
      .where('participants', arrayContains: currentUserId)
      .snapshots()
      .map((snap) {
        final chats = snap.docs
            .map((doc) {
              final data = doc.data();
              final participants = List<String>.from(
                data['participants'] ?? [],
              );
              final otherId = participants.firstWhere(
                (p) => p != currentUserId,
                orElse: () => '',
              );
              return RecentChat(
                conversationId: doc.id,
                otherUserId: otherId,
                lastMessageText: data['lastMessageText'] as String? ?? '',
                lastMessageAt:
                    (data['lastMessageAt'] as Timestamp?)?.toDate() ??
                    DateTime.now(),
                unreadCount: (data['unreadCount_$currentUserId'] as int?) ?? 0,
              );
            })
            .where(
              (chat) =>
                  chat.otherUserId.isNotEmpty &&
                  chat.otherUserId != currentUserId,
            )
            .toList();
        chats.sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
        return chats;
      });
}

Stream<List<ChatMessage>> getMessagesStream(String conversationId) {
  return _db
      .collection('chats')
      .doc(conversationId)
      .collection('messages')
      .snapshots()
      .map((snap) {
        final msgs = snap.docs.map(ChatMessage.fromFirestore).toList();
        msgs.sort((a, b) => a.timestamp.compareTo(b.timestamp));
        return msgs;
      });
}

// ─────────────────────────────────────────────────────────────────────────────
// Chat Service (write operations)
// ─────────────────────────────────────────────────────────────────────────────

class ChatService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<void> sendMessage({
    required String senderId,
    required String receiverId,
    required String text,
  }) async {
    final conversationId = getChatRoomId(senderId, receiverId);
    final now = DateTime.now();

    final message = ChatMessage(
      id: '',
      senderId: senderId,
      receiverId: receiverId,
      text: text,
      timestamp: now,
      isRead: false,
    );

    final batch = _firestore.batch();

    final msgRef = _firestore
        .collection('chats')
        .doc(conversationId)
        .collection('messages')
        .doc();
    batch.set(msgRef, message.toMap());

    final convRef = _firestore.collection('chats').doc(conversationId);
    batch.set(convRef, {
      'participants': [senderId, receiverId],
      'lastMessageAt': Timestamp.fromDate(now),
      'lastMessageText': text,
      'unreadCount_$receiverId': FieldValue.increment(1),
    }, SetOptions(merge: true));

    await batch.commit();
  }

  Future<void> markAsRead({
    required String conversationId,
    required String currentUserId,
  }) async {
    await _firestore.collection('chats').doc(conversationId).set({
      'unreadCount_$currentUserId': 0,
    }, SetOptions(merge: true));
  }
}

final chatServiceProvider = Provider<ChatService>((ref) => ChatService());
