import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:window_manager/window_manager.dart';
import 'package:http/http.dart' as http;
import 'services/auth_service.dart';
import 'theme/app_theme.dart';
import 'utils/app_router.dart';
import 'providers/settings_provider.dart';
import 'services/document_storage_service.dart';

const bool kDocumentsOnlyMode = bool.fromEnvironment('DOCUMENTS_ONLY', defaultValue: true);

Process? _engineProcess;

/// Engine.exe ko start karo aur ready hone ka wait karo
Future<void> _startBackendEngine() async {
  if (kIsWeb) return;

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

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  // Initialize offline document storage folders (Reports, Printouts, Downloads)
  try {
    await DocumentStorageService.instance.ensureDirectoriesExist();
  } catch (e) {
    debugPrint("Storage init error: $e");
  }

  // ✅ Backend engine auto-start (installed mode)
  await _startBackendEngine();

  // Auto-login to Admin Dashboard
  try {
    await AuthService().autoAuthenticateDevSession();
  } catch (e) {
    debugPrint("Auto-login error: $e");
  }

  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    await windowManager.ensureInitialized();
    final WindowOptions windowOptions = WindowOptions(
      size: const Size(1280, 800),
      minimumSize: const Size(1024, 600),
      center: true,
      backgroundColor: Colors.transparent,
      skipTaskbar: false,
      titleBarStyle: TitleBarStyle.normal,
      title: kDocumentsOnlyMode ? 'ApexDesk - Document Management System' : 'Office Management System',
    );
    windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    final companySettings = ref.watch(companySettingsProvider);

    final primaryColor = Color(
      int.tryParse(companySettings.primaryAccentColor) ?? 0xFF4F46E5,
    );

    return MaterialApp.router(
      title: kDocumentsOnlyMode ? 'ApexDesk Documents' : companySettings.companyName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(primaryColor),
      darkTheme: AppTheme.darkTheme(primaryColor),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
