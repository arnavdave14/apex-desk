import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../utils/app_router.dart';
import 'auth_service.dart';

class AdminSessionManager {
  static final AdminSessionManager instance = AdminSessionManager._internal();

  AdminSessionManager._internal();

  WebSocket? _socket;
  Timer? _pollingTimer;
  Timer? _pingTimer;
  bool _isMonitoring = false;
  String? _currentToken;
  String? _currentSessionId;
  bool _isHandlingRevocation = false;

  final _revocationStreamController = StreamController<String>.broadcast();
  Stream<String> get onSessionRevoked => _revocationStreamController.stream;

  void startMonitoring(String token, String? sessionId) {
    if (_isMonitoring && _currentToken == token && _currentSessionId == sessionId) {
      return;
    }
    stopMonitoring();

    _currentToken = token;
    _currentSessionId = sessionId;
    _isMonitoring = true;
    _isHandlingRevocation = false;

    _connectWebSocket();
    _startPollingFallback();
  }

  void stopMonitoring() {
    _isMonitoring = false;
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _pingTimer?.cancel();
    _pingTimer = null;
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
  }

  void _connectWebSocket() async {
    if (!_isMonitoring || _currentToken == null) return;

    try {
      final wsUrl = 'ws://127.0.0.1:8000/ws/admin/session?token=$_currentToken';
      _socket = await WebSocket.connect(wsUrl).timeout(const Duration(seconds: 5));

      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (_socket != null && _socket!.readyState == WebSocket.open) {
          try {
            _socket!.add('ping');
          } catch (_) {}
        }
      });

      _socket!.listen(
        (data) {
          try {
            if (data is String) {
              if (data == 'pong') return;
              final msg = jsonDecode(data);
              if (msg['type'] == 'SESSION_REVOKED') {
                handleRevocation(msg['message'] ?? 'Your account was signed in on another device. You have been logged out from this device.');
              }
            }
          } catch (e) {
            debugPrint("WebSocket message decode error: $e");
          }
        },
        onError: (err) {
          _retryWebSocket();
        },
        onDone: () {
          if (_socket?.closeCode == 1008 || _socket?.closeReason == 'SESSION_REVOKED') {
            handleRevocation('Your account was signed in on another device. You have been logged out from this device.');
          } else {
            _retryWebSocket();
          }
        },
      );
    } catch (_) {
      // Silent fallback to polling
    }
  }

  void _retryWebSocket() {
    if (!_isMonitoring || _isHandlingRevocation) return;
    Future.delayed(const Duration(seconds: 15), () {
      if (_isMonitoring && !_isHandlingRevocation) {
        _connectWebSocket();
      }
    });
  }

  void _startPollingFallback() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 20), (_) async {
      if (!_isMonitoring || _isHandlingRevocation) return;
      final authService = AuthService();
      final status = await authService.checkSessionStatus();
      if (status['active'] == false && (status['reason'] == 'SESSION_REVOKED' || status['reason'] == 'ACCOUNT_INACTIVE')) {
        handleRevocation('Your account was signed in on another device. You have been logged out from this device.');
      }
    });
  }

  void handleRevocation([String? message]) async {
    if (_isHandlingRevocation) return;
    _isHandlingRevocation = true;
    stopMonitoring();

    final authService = AuthService();
    await authService.clearLocalSession();

    final msg = message ?? 'Your account was signed in on another device. You have been logged out from this device.';
    _revocationStreamController.add(msg);

    final context = rootNavigatorKey.currentContext;
    if (context != null && context.mounted) {
      GoRouter.of(context).go('/login');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.info_outline, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  msg,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFFEF4444),
          duration: const Duration(seconds: 6),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }
}
