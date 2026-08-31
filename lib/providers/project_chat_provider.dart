import 'dart:async';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;
import '../models/project_message_model.dart';
import '../services/project_chat_service.dart';
import 'auth_provider.dart';
import 'profile_provider.dart';

final projectChatServiceProvider =
    Provider<ProjectChatService>((ref) => ProjectChatService());

// ─── State Model ─────────────────────────────────────────────
class ProjectChatState {
  final List<ProjectMessageModel> messages;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final bool isSending;
  final bool isConnected;
  final bool isPollingFallback;
  final int unreadCount;
  final String? errorMessage;
  final ProjectMessageModel? replyingTo;
  final Set<String> typingUsers;

  const ProjectChatState({
    this.messages = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = true,
    this.isSending = false,
    this.isConnected = false,
    this.isPollingFallback = false,
    this.unreadCount = 0,
    this.errorMessage,
    this.replyingTo,
    this.typingUsers = const {},
  });

  ProjectChatState copyWith({
    List<ProjectMessageModel>? messages,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    bool? isSending,
    bool? isConnected,
    bool? isPollingFallback,
    int? unreadCount,
    String? errorMessage,
    ProjectMessageModel? replyingTo,
    bool clearReplyingTo = false,
    Set<String>? typingUsers,
  }) {
    return ProjectChatState(
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      isSending: isSending ?? this.isSending,
      isConnected: isConnected ?? this.isConnected,
      isPollingFallback: isPollingFallback ?? this.isPollingFallback,
      unreadCount: unreadCount ?? this.unreadCount,
      errorMessage: errorMessage,
      replyingTo: clearReplyingTo ? null : (replyingTo ?? this.replyingTo),
      typingUsers: typingUsers ?? this.typingUsers,
    );
  }
}

// ─── Notifier ────────────────────────────────────────────────
class ProjectChatNotifier extends StateNotifier<ProjectChatState> {
  final int projectId;
  final ProjectChatService _service;
  final Ref _ref;

  WebSocket? _socket;
  Timer? _pollingTimer;
  Timer? _pingTimer;
  final Map<String, Timer> _typingTimers = {};
  bool _isDisposed = false;

  ProjectChatNotifier(this.projectId, this._service, this._ref)
      : super(const ProjectChatState()) {
    init();
  }

  Future<void> init() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final list = await _service.fetchMessages(projectId, limit: 50);
      if (_isDisposed) return;
      state = state.copyWith(
        messages: list,
        isLoading: false,
        hasMore: list.length >= 50,
      );

      if (list.isNotEmpty) {
        _markAsRead(list.last.id);
      }

      await _connectWebSocket();
    } catch (e) {
      if (_isDisposed) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Failed to load messages: $e',
      );
      _startPollingFallback();
    }
  }

  // ─── Connect WebSocket with Fallback ───
  Future<void> _connectWebSocket() async {
    _socket?.close();
    _socket = null;

    final socket = await _service.connectWebSocket(
      projectId,
      onMessage: _handleWebSocketMessage,
      onDone: () {
        if (!_isDisposed) {
          state = state.copyWith(isConnected: false);
          _startPollingFallback();
        }
      },
      onError: (e) {
        if (!_isDisposed) {
          state = state.copyWith(isConnected: false);
          _startPollingFallback();
        }
      },
    );

    if (_isDisposed) {
      socket?.close();
      return;
    }

    if (socket != null) {
      _socket = socket;
      _stopPollingFallback();
      state = state.copyWith(isConnected: true, isPollingFallback: false);

      // Setup 25-second ping to keep connection healthy
      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        if (_socket != null && !_isDisposed) {
          try {
            _socket!.add('{"type":"ping"}');
          } catch (_) {}
        }
      });
    } else {
      state = state.copyWith(isConnected: false);
      _startPollingFallback();
    }
  }

  void _handleWebSocketMessage(Map<String, dynamic> data) {
    if (_isDisposed) return;
    final type = data['type']?.toString();

    if (type == 'new_message' && data['message'] != null) {
      final newMsg = ProjectMessageModel.fromJson(data['message']);
      if (newMsg.projectId == projectId) {
        // Clear typing indicator for sender
        if (newMsg.senderName.isNotEmpty) {
          _removeTypingUser(newMsg.senderName);
        }

        final exists = state.messages.any((m) => m.id == newMsg.id);
        if (!exists) {
          // Remove any temporary optimistic message if matching
          final filtered = state.messages.where((m) {
            if (m.isSending && (m.message == newMsg.message || m.attachmentName == newMsg.attachmentName)) {
              return false;
            }
            return true;
          }).toList();

          state = state.copyWith(messages: [...filtered, newMsg]);
          _markAsRead(newMsg.id);
        }
      }
    } else if (type == 'edit_message' && data['message'] != null) {
      final updatedMsg = ProjectMessageModel.fromJson(data['message']);
      state = state.copyWith(
        messages: state.messages.map((m) => m.id == updatedMsg.id ? updatedMsg : m).toList(),
      );
    } else if (type == 'delete_message' && data['message'] != null) {
      final deletedMsg = ProjectMessageModel.fromJson(data['message']);
      state = state.copyWith(
        messages: state.messages.map((m) => m.id == deletedMsg.id ? deletedMsg : m).toList(),
      );
    } else if (type == 'messages_read') {
      final lastId = (data['last_read_message_id'] as num?)?.toInt() ?? 0;
      if (lastId > 0) {
        state = state.copyWith(
          messages: state.messages.map((m) {
            if (m.id <= lastId && !m.isRead) {
              return m.copyWith(isRead: true);
            }
            return m;
          }).toList(),
        );
      }
    } else if (type == 'typing_start') {

      final userName = data['user_name']?.toString() ?? 'Someone';
      _addTypingUser(userName);
    } else if (type == 'typing_stop') {
      final userName = data['user_name']?.toString() ?? 'Someone';
      _removeTypingUser(userName);
    }
  }

  void _addTypingUser(String userName) {
    _typingTimers[userName]?.cancel();
    final updated = Set<String>.from(state.typingUsers)..add(userName);
    state = state.copyWith(typingUsers: updated);

    // Auto-remove after 4 seconds if no stop signal arrived
    _typingTimers[userName] = Timer(const Duration(seconds: 4), () {
      _removeTypingUser(userName);
    });
  }

  void _removeTypingUser(String userName) {
    _typingTimers[userName]?.cancel();
    _typingTimers.remove(userName);
    final updated = Set<String>.from(state.typingUsers)..remove(userName);
    state = state.copyWith(typingUsers: updated);
  }

  void sendTyping(bool isTyping) {
    if (_socket != null && !_isDisposed && state.isConnected) {
      try {
        final action = isTyping ? 'typing_start' : 'typing_stop';
        _socket!.add('{"type":"$action"}');
      } catch (_) {}
    }
  }

  // ─── Polling Fallback ───
  void _startPollingFallback() {
    if (_pollingTimer != null && _pollingTimer!.isActive) return;
    state = state.copyWith(isPollingFallback: true);

    _pollingTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (_isDisposed) return;
      try {
        final list = await _service.fetchMessages(projectId, limit: 50);
        if (_isDisposed) return;
        if (list.isNotEmpty && list.length != state.messages.length) {
          state = state.copyWith(messages: list);
          _markAsRead(list.last.id);
        }
      } catch (_) {}
    });
  }

  void _stopPollingFallback() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
  }

  // ─── Mark As Read ───
  Future<void> _markAsRead(int lastMessageId) async {
    try {
      final unread = await _service.markAsRead(projectId, lastMessageId);
      if (!_isDisposed) {
        state = state.copyWith(unreadCount: unread);
      }
    } catch (_) {}
  }

  // ─── Load More (Cursor Pagination) ───
  Future<void> loadMoreOlderMessages() async {
    if (state.isLoadingMore || !state.hasMore || state.messages.isEmpty) return;

    state = state.copyWith(isLoadingMore: true);
    final oldestId = state.messages.first.id;

    try {
      final olderList = await _service.fetchMessages(
        projectId,
        limit: 40,
        beforeId: oldestId,
      );

      if (_isDisposed) return;

      if (olderList.isEmpty) {
        state = state.copyWith(isLoadingMore: false, hasMore: false);
      } else {
        state = state.copyWith(
          messages: [...olderList, ...state.messages],
          isLoadingMore: false,
          hasMore: olderList.length >= 40,
        );
      }
    } catch (e) {
      if (_isDisposed) return;
      state = state.copyWith(isLoadingMore: false);
    }

  }

  // ─── Send Message ───
  Future<void> sendMessage({
    required String text,
    String? attachmentUrl,
    String? attachmentName,
    String? attachmentSize,
    String messageType = 'TEXT',
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty && attachmentUrl == null) return;

    final currentUser = _ref.read(currentUserProvider).asData?.value;
    final userProfile = _ref.read(profileProvider);
    final reply = state.replyingTo;

    final senderName = (currentUser?.name.isNotEmpty ?? false)
        ? currentUser!.name
        : (userProfile.name.isNotEmpty ? userProfile.name : 'Me');
    final senderRole = (currentUser?.role.isNotEmpty ?? false)
        ? currentUser!.role.toUpperCase()
        : 'EMPLOYEE';
    final senderEmployeeId =
        currentUser?.employeeId ?? (userProfile.employeeId.isNotEmpty ? userProfile.employeeId : null);
    final senderId =
        currentUser?.uid != null ? int.tryParse(currentUser!.uid) : null;

    // Temporary optimistic message
    final tempMsg = ProjectMessageModel(
      id: -DateTime.now().millisecondsSinceEpoch,
      projectId: projectId,
      senderId: senderId,
      senderName: senderName,
      senderEmployeeId: senderEmployeeId,
      senderRole: senderRole,
      message: cleanText.isNotEmpty ? cleanText : (attachmentName ?? 'Attachment'),
      messageType: messageType,
      attachmentUrl: attachmentUrl,
      attachmentName: attachmentName,
      attachmentSize: attachmentSize,
      replyToId: reply?.id,
      replyToText: reply?.message,
      replyToSender: reply?.senderName,
      createdAt: DateTime.now(),
      isSending: true,
    );

    state = state.copyWith(
      messages: [...state.messages, tempMsg],
      isSending: true,
      clearReplyingTo: true,
    );

    try {
      final payload = {
        'message': cleanText,
        'message_type': messageType,
        if (attachmentUrl != null) 'attachment_url': attachmentUrl,
        if (attachmentName != null) 'attachment_name': attachmentName,
        if (attachmentSize != null) 'attachment_size': attachmentSize,
        if (reply != null) 'reply_to_id': reply.id,
      };

      final created = await _service.sendMessage(projectId, payload);
      if (_isDisposed) return;

      if (created != null) {
        final updatedList = state.messages.map((m) {
          if (m.id == tempMsg.id) return created;
          return m;
        }).toList();

        // Ensure newly created is in list
        if (!updatedList.any((m) => m.id == created.id)) {
          updatedList.add(created);
        }

        state = state.copyWith(messages: updatedList, isSending: false);
      }
    } catch (e) {
      if (_isDisposed) return;
      final failedList = state.messages.map((m) {
        if (m.id == tempMsg.id) {
          return m.copyWith(isSending: false, sendFailed: true);
        }
        return m;
      }).toList();
      state = state.copyWith(messages: failedList, isSending: false);
    }
  }

  // ─── Edit Message ───
  Future<void> editMessage(int messageId, String newText) async {
    final updated = await _service.editMessage(projectId, messageId, newText);
    if (updated != null && !_isDisposed) {
      state = state.copyWith(
        messages: state.messages.map((m) => m.id == messageId ? updated : m).toList(),
      );
    }
  }

  // ─── Delete Message ───
  Future<void> deleteMessage(int messageId) async {
    final success = await _service.deleteMessage(projectId, messageId);
    if (success && !_isDisposed) {
      state = state.copyWith(
        messages: state.messages.map((m) {
          if (m.id == messageId) {
            return m.copyWith(
              isDeleted: true,
              message: 'This message was deleted',
              attachmentUrl: null,
            );
          }
          return m;
        }).toList(),
      );
    }
  }

  void setReplyingTo(ProjectMessageModel? message) {
    state = state.copyWith(replyingTo: message, clearReplyingTo: message == null);
  }

  @override
  void dispose() {
    _isDisposed = true;
    _pingTimer?.cancel();
    _stopPollingFallback();
    _socket?.close();
    _socket = null;
    super.dispose();
  }
}

// ─── Riverpod Family Providers ───────────────────────────────
final projectChatProvider = StateNotifierProvider.family
    .autoDispose<ProjectChatNotifier, ProjectChatState, int>((ref, projectId) {
  final service = ref.read(projectChatServiceProvider);
  return ProjectChatNotifier(projectId, service, ref);
});

final projectUnreadCountProvider =
    FutureProvider.family.autoDispose<int, int>((ref, projectId) async {
  final service = ref.read(projectChatServiceProvider);
  return await service.fetchUnreadCount(projectId);
});
