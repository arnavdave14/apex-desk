import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../providers/attendance_provider.dart';
import '../providers/dashboard_provider.dart';
import '../providers/document_provider.dart';
import '../providers/employees_provider.dart';
import '../providers/inquiry_provider.dart';
import '../providers/leave_provider.dart';
// import '../providers/ledger_provider.dart';
import '../providers/notification_provider.dart';
// import '../providers/payment_ledger_provider.dart';
import '../providers/projects_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/today_tasks_provider.dart';
import '../providers/workspace_chat_unread_provider.dart';
import 'api_client.dart';
import 'api_config.dart';

/// Listens to FastAPI's `/ws/sync` broadcast channel and invalidates/refreshes
/// Riverpod providers whenever PostgreSQL records change, keeping all views in real-time sync.
class RealtimeSyncService {
  RealtimeSyncService._();
  static final RealtimeSyncService instance = RealtimeSyncService._();

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _reconnectTimer;
  Timer? _heartbeatTimer;
  final Map<String, Timer> _debounceTimers = {};
  WidgetRef? _ref;
  bool _started = false;
  String? _rejectedToken;
  int _consecutiveFailures = 0;

  void start(WidgetRef ref) {
    _ref = ref;
    if (_started) return;
    _started = true;
    _connect();
  }

  void stop() {
    _started = false;
    _rejectedToken = null;
    _consecutiveFailures = 0;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    for (final t in _debounceTimers.values) {
      t.cancel();
    }
    _debounceTimers.clear();
    _sub?.cancel();
    _channel?.sink.close();
    _channel = null;
  }

  Future<void> _connect() async {
    if (!_started) return;
    try {
      final token = await ApiClient.instance.getToken();
      if (token == null || token.isEmpty || token == _rejectedToken) {
        _scheduleReconnect(delaySeconds: 4);
        return;
      }

      final httpBase = ApiConfig.baseUrl;
      final wsBase = httpBase.startsWith('https://')
          ? httpBase.replaceFirst('https://', 'wss://')
          : httpBase.replaceFirst('http://', 'ws://');
      final uri = Uri.parse('$wsBase/ws/sync?token=$token');

      final channel = WebSocketChannel.connect(uri);
      await channel.ready;
      if (!_started) {
        await channel.sink.close();
        return;
      }

      _consecutiveFailures = 0;
      _channel = channel;
      _sub?.cancel();
      _sub = channel.stream.listen(
        (raw) => _handleMessage(raw, token),
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
        cancelOnError: true,
      );

      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 10), (_) {
        try {
          _channel?.sink.add('ping');
        } catch (_) {
          _scheduleReconnect();
        }
      });
    } catch (e) {
      _consecutiveFailures++;
      if (_consecutiveFailures == 1) {
        debugPrint('[RealtimeSync] Waiting for backend at ${ApiConfig.baseUrl} ($e)');
      }
      final backoff = _consecutiveFailures <= 2
          ? 3
          : (_consecutiveFailures <= 5 ? 8 : 20);
      _scheduleReconnect(delaySeconds: backoff);
    }
  }

  void _scheduleReconnect({int delaySeconds = 2}) {
    if (!_started) return;
    _heartbeatTimer?.cancel();
    _sub?.cancel();
    _channel = null;
    if (_reconnectTimer?.isActive ?? false) return;
    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () {
      _connect();
    });
  }

  void _handleMessage(dynamic raw, String token) {
    if (!_started || raw is! String) return;
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return;
      if (data['type'] == 'auth_invalid') {
        _rejectedToken = token;
        _channel?.sink.close();
        _scheduleReconnect(delaySeconds: 5);
        return;
      }
      if (data['type'] != 'sync') return;
      final domain = (data['domain'] ?? 'general').toString();
      _scheduleRefresh(domain);
    } catch (_) {}
  }

  void _scheduleRefresh(String domain) {
    _debounceTimers[domain]?.cancel();
    _debounceTimers[domain] = Timer(const Duration(milliseconds: 250), () {
      final ref = _ref;
      if (ref == null || !_started) return;
      _refreshDomain(ref, domain);
    });
  }

  void _refreshDomain(WidgetRef ref, String domain) {
    try {
      switch (domain) {
        case 'settings':
          ref.read(companySettingsProvider.notifier).loadSettings();
          break;
        case 'employees':
          ref.read(employeesProvider.notifier).refresh();
          break;
        case 'attendance':
          ref.read(attendanceProvider.notifier).refreshDashboard();
          break;
        case 'leaves':
          ref.read(adminLeavesProvider.notifier).refresh();
          ref.invalidate(employeeLeavesProvider);
          ref.invalidate(adminLeaveTypesProvider);
          ref.invalidate(employeeLeaveTypesProvider);
          break;
        case 'tasks':
          ref.read(todayTasksProvider.notifier).refresh();
          ref.read(allWorkspaceTasksProvider.notifier).refresh();
          ref.read(projectsProvider.notifier).refresh();
          break;
        case 'projects':
          ref.read(projectsProvider.notifier).refresh();
          break;
        case 'leads':
          ref.read(leadsProvider.notifier).refresh();
          break;
        case 'chat':
        case 'messages':
          ref.read(workspaceChatUnreadProvider.notifier).refresh();
          ref.read(projectsProvider.notifier).refresh();
          break;
        case 'ledger':
        case 'payment':
          // Payment section removed (not connected to ERP)
          break;
        case 'documents':
          ref.read(documentListProvider.notifier).loadDocuments();
          break;
        case 'notifications':
          ref.read(notificationProvider.notifier).loadLiveNotifications(force: true);
          break;
        case 'dashboard':
          ref.invalidate(announcementsProvider);
          ref.invalidate(holidaysProvider);
          break;
      }
    } catch (e) {
      debugPrint('[RealtimeSync] Refresh failed for $domain: $e');
    }
  }
}

