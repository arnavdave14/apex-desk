import 'dart:io' show Platform, Process;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';
import '../utils/app_router.dart';
import 'api_config.dart';

/// Manages Windows kiosk lock (until Time In), close confirmation (when timed
/// in), and native shutdown auto-punch-out synchronization.
class WindowGuardService with WindowListener {
  WindowGuardService._();
  static final WindowGuardService instance = WindowGuardService._();

  static const MethodChannel _channel = MethodChannel('apex_desk/window_guard');

  bool _initialized = false;
  bool _isLocked = false;
  bool? _appliedLock;
  bool? _appliedAutoStart;
  bool _isClockedIn = false;
  bool _isDialogOpen = false;

  Future<void> Function()? _onConfirmClockOut;
  VoidCallback? _onSystemShutdown;

  bool get isWindowsDesktop => !kIsWeb && Platform.isWindows;

  Future<void> initialize({
    required Future<void> Function() onConfirmClockOut,
    VoidCallback? onSystemShutdown,
  }) async {
    _onConfirmClockOut = onConfirmClockOut;
    _onSystemShutdown = onSystemShutdown;
    if (!isWindowsDesktop || _initialized) return;
    _initialized = true;

    windowManager.addListener(this);
    await windowManager.setPreventClose(true);

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSystemShutdown') {
        _onSystemShutdown?.call();
      }
    });
  }

  Future<void> dispose() async {
    if (!isWindowsDesktop || !_initialized) return;
    windowManager.removeListener(this);
    try {
      await _channel.invokeMethod('setKioskLock', {'locked': false});
    } catch (_) {}
    _initialized = false;
  }

  Future<void> updateGuardState({
    required bool lockScreen,
    required bool isClockedIn,
  }) async {
    if (!isWindowsDesktop) return;
    _isLocked = lockScreen;
    _isClockedIn = isClockedIn;

    if (_appliedLock != lockScreen) {
      _appliedLock = lockScreen;
      try {
        if (lockScreen) {
          await windowManager.setPreventClose(true);
          await windowManager.setAlwaysOnTop(true);
          await windowManager.setFullScreen(true);
          await windowManager.show();
          await windowManager.focus();
          await _channel.invokeMethod('setKioskLock', {'locked': true});
        } else {
          await _channel.invokeMethod('setKioskLock', {'locked': false});
          await windowManager.setAlwaysOnTop(false);
          await windowManager.setFullScreen(false);
        }
      } catch (e) {
        debugPrint('[WindowGuard] Error updating lock state: $e');
      }
    }

    await syncShutdownConfig();
  }

  /// Adds or removes the Windows per-user Run registry key so auto-start on
  /// PC login follows the Admin Panel toggle.
  Future<void> syncAutoStart(bool enabled) async {
    if (!isWindowsDesktop || _appliedAutoStart == enabled) return;
    _appliedAutoStart = enabled;
    const runKey = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
    try {
      if (enabled) {
        final exePath = Platform.resolvedExecutable;
        await Process.run('reg', [
          'add',
          runKey,
          '/v',
          'ApexDesk',
          '/t',
          'REG_SZ',
          '/d',
          '"$exePath"',
          '/f',
        ]);
      } else {
        await Process.run('reg', [
          'delete',
          runKey,
          '/v',
          'ApexDesk',
          '/f',
        ]);
      }
    } catch (e) {
      debugPrint('[WindowGuard] Error updating auto-start registry: $e');
    }
  }

  Future<void> syncShutdownConfig() async {
    if (!isWindowsDesktop) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? '';
      await _channel.invokeMethod('setShutdownConfig', {
        'baseUrl': ApiConfig.baseUrl,
        'token': token,
        'shouldAutoClockOut': _isClockedIn && token.isNotEmpty,
      });
    } catch (e) {
      debugPrint('[WindowGuard] Error syncing shutdown config: $e');
    }
  }

  @override
  Future<void> onWindowClose() async {
    if (!isWindowsDesktop) return;
    if (_isLocked) {
      // Locked waiting for Time In — do not allow closing.
      return;
    }

    if (_isClockedIn) {
      if (_isDialogOpen) return;
      final ctx = rootNavigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) return;

      _isDialogOpen = true;
      try {
        await windowManager.show();
        await windowManager.focus();

        final dialogContext = rootNavigatorKey.currentContext;
        if (dialogContext == null || !dialogContext.mounted) return;

        final confirmed = await showDialog<bool>(
          context: dialogContext,
          barrierDismissible: false,
          builder: (dialogCtx) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.logout_rounded, color: Colors.orange),
                SizedBox(width: 10),
                Text('Confirm Time Out'),
              ],
            ),
            content: const Text(
              'You are currently timed in. Do you want to Time Out and close ApexDesk?\n\n'
              'Note: If your PC shuts down or restarts, Time Out is recorded automatically.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(false),
                child: const Text('Stay Timed In'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(dialogCtx).pop(true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.shade600,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Time Out & Close'),
              ),
            ],
          ),
        );

        if (confirmed == true) {
          await _onConfirmClockOut?.call();
          await windowManager.setPreventClose(false);
          await windowManager.destroy();
        }
      } finally {
        _isDialogOpen = false;
      }
      return;
    }

    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }
}
