import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

Process? _engineProcess;

/// Engine.exe ko start karo aur ready hone ka wait karo
Future<void> startBackendEngine() async {
  if (kIsWeb || !Platform.isWindows) return;

  // Agar pehle se chal raha hai toh dobara mat chalao
  try {
    final pingResp = await http.get(Uri.parse('http://127.0.0.1:8000/health')).timeout(const Duration(seconds: 1));
    if (pingResp.statusCode == 200) {
      debugPrint('[Engine] Already running on port 8000.');
      return;
    }
  } catch (_) {}

  // Engine path: app ke saath wala engine\ folder
  final appDir = File(Platform.resolvedExecutable).parent.path;
  String engineExe = '$appDir\\engine\\engine.exe';
  String engineWorkDir = '$appDir\\engine';

  if (!File(engineExe).existsSync()) {
    if (File('$appDir\\engine\\engine\\engine.exe').existsSync()) {
      engineExe = '$appDir\\engine\\engine\\engine.exe';
      engineWorkDir = '$appDir\\engine\\engine';
    } else if (File('$appDir\\..\\..\\..\\..\\backend_dist\\engine\\engine.exe').existsSync()) {
      engineExe = '$appDir\\..\\..\\..\\..\\backend_dist\\engine\\engine.exe';
      engineWorkDir = '$appDir\\..\\..\\..\\..\\backend_dist\\engine';
    } else if (File('$appDir\\backend_dist\\engine\\engine.exe').existsSync()) {
      engineExe = '$appDir\\backend_dist\\engine\\engine.exe';
      engineWorkDir = '$appDir\\backend_dist\\engine';
    } else {
      debugPrint('[Engine] engine.exe not found at $engineExe — skipping (dev mode?)');
      return;
    }
  }

  debugPrint('[Engine] Starting engine from: $engineExe in dir: $engineWorkDir');
  try {
    _engineProcess = await Process.start(
      engineExe,
      [],
      workingDirectory: engineWorkDir,
      mode: ProcessStartMode.detached,
    );
    debugPrint('[Engine] Started with PID: ${_engineProcess?.pid}');
  } catch (e) {
    debugPrint('[Engine] Failed to start: $e');
    return;
  }

  // API ready hone ka wait karo — max 15 seconds
  for (int i = 0; i < 30; i++) {
    await Future.delayed(const Duration(milliseconds: 500));
    try {
      final resp = await http.get(Uri.parse('http://127.0.0.1:8000/health')).timeout(const Duration(seconds: 1));
      if (resp.statusCode == 200) {
        debugPrint('[Engine] Ready after ${(i + 1) * 0.5}s');
        return;
      }
    } catch (_) {}
  }
  debugPrint('[Engine] Warning: engine did not respond in 15s, continuing anyway.');
}
