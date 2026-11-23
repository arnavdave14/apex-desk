import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;
import 'package:http/http.dart' as http;
import '../services/api_client.dart';
import '../services/api_config.dart';

class WorkspaceChatUnreadState {
  final int totalUnread;
  final Map<int, int> byProject;
  final Map<String, int> bySender;
  final Map<String, dynamic>? latest;

  const WorkspaceChatUnreadState({
    this.totalUnread = 0,
    this.byProject = const {},
    this.bySender = const {},
    this.latest,
  });

  int unreadFor(int projectId, {String? senderName, String? senderId}) {
    if (projectId > 0 && (byProject[projectId] ?? 0) > 0) {
      return byProject[projectId]!;
    }
    if (senderName != null && senderName.isNotEmpty) {
      final sCount = bySender[senderName.trim().toLowerCase()] ?? 0;
      if (sCount > 0) return sCount;
    }
    if (senderId != null && senderId.isNotEmpty) {
      final idCount = bySender[senderId.trim().toLowerCase()] ?? 0;
      if (idCount > 0) return idCount;
    }
    return 0;
  }

  WorkspaceChatUnreadState copyWith({
    int? totalUnread,
    Map<int, int>? byProject,
    Map<String, int>? bySender,
    Map<String, dynamic>? latest,
  }) {
    return WorkspaceChatUnreadState(
      totalUnread: totalUnread ?? this.totalUnread,
      byProject: byProject ?? this.byProject,
      bySender: bySender ?? this.bySender,
      latest: latest ?? this.latest,
    );
  }
}

class WorkspaceChatUnreadNotifier extends StateNotifier<WorkspaceChatUnreadState> {
  Timer? _pollTimer;
  bool _isFetching = false;
  int _lastKnownTotal = 0;

  // Stream to notify UI of newly arrived messages
  final _newChatStreamController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get newChatStream => _newChatStreamController.stream;

  WorkspaceChatUnreadNotifier() : super(const WorkspaceChatUnreadState()) {
    refresh();
    _startPeriodicWatcher();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _newChatStreamController.close();
    super.dispose();
  }

  void _startPeriodicWatcher() {
    _pollTimer?.cancel();
    // Refresh unread counts every 4 seconds to ensure instant notification
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      refresh();
    });
  }

  Future<void> refresh() async {
    if (_isFetching) return;
    _isFetching = true;
    try {
      final token = await ApiClient.instance.getToken();
      if (token == null || token.isEmpty) {
        _isFetching = false;
        return;
      }

      final uri = Uri.parse('${ApiConfig.baseUrl}/core/messages/unread-summary');
      final response = await http.get(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final rawByProj = data['by_project'] as Map<String, dynamic>? ?? {};
        final Map<int, int> byProject = {};
        rawByProj.forEach((k, v) {
          final pid = int.tryParse(k);
          if (pid != null && v is num && v > 0) {
            byProject[pid] = v.toInt();
          }
        });

        final rawBySender = data['by_sender'] as Map<String, dynamic>? ?? {};
        final Map<String, int> bySender = {};
        rawBySender.forEach((k, v) {
          if (k.isNotEmpty && v is num && v > 0) {
            bySender[k.toLowerCase()] = v.toInt();
          }
        });

        final total = (data['total_unread'] as num?)?.toInt() ?? 0;
        final latest = data['latest'] as Map<String, dynamic>?;

        // If new unread message arrived, broadcast to UI for alert toast
        if (total > _lastKnownTotal && latest != null) {
          _newChatStreamController.add(latest);
        }
        _lastKnownTotal = total;

        state = state.copyWith(
          totalUnread: total,
          byProject: byProject,
          bySender: bySender,
          latest: latest,
        );
      }
    } catch (e) {
      debugPrint('[WorkspaceChatUnreadNotifier] refresh error: $e');
    } finally {
      _isFetching = false;
    }
  }

  void markProjectRead(int projectId, {String? senderName, String? senderId}) {
    final currentCount = (projectId > 0 ? (state.byProject[projectId] ?? 0) : 0);
    final bySenderCount = (senderName != null ? (state.bySender[senderName.trim().toLowerCase()] ?? 0) : 0);
    final countToDeduct = currentCount > 0 ? currentCount : bySenderCount;

    final updatedProj = Map<int, int>.from(state.byProject);
    if (projectId > 0) updatedProj.remove(projectId);

    final updatedSender = Map<String, int>.from(state.bySender);
    if (senderName != null) updatedSender.remove(senderName.trim().toLowerCase());
    if (senderId != null) updatedSender.remove(senderId.trim().toLowerCase());

    final newTotal = (state.totalUnread - countToDeduct).clamp(0, 999999);
    _lastKnownTotal = newTotal;
    state = state.copyWith(
      totalUnread: newTotal,
      byProject: updatedProj,
      bySender: updatedSender,
    );
  }
}

final workspaceChatUnreadProvider =
    StateNotifierProvider<WorkspaceChatUnreadNotifier, WorkspaceChatUnreadState>((ref) {
  return WorkspaceChatUnreadNotifier();
});
