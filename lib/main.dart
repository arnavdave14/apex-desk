import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';
import 'package:window_manager/window_manager.dart';
import 'services/api_client.dart';
import 'services/api_config.dart';
import 'services/app_update_service.dart';
import 'services/super_vault_service.dart';
import 'services/auth_service.dart';
import 'services/backend_engine_service.dart';
import 'theme/app_theme.dart';
import 'utils/app_router.dart';
import 'providers/attendance_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/settings_provider.dart';
import 'services/document_storage_service.dart';
import 'services/realtime_sync_service.dart';
import 'services/window_guard_service.dart';
import 'widgets/attendance_lock_gate.dart';

const bool kDocumentsOnlyMode = bool.fromEnvironment('DOCUMENTS_ONLY', defaultValue: false);
const bool kDevAutoAuth = bool.fromEnvironment('DEV_AUTO_AUTH', defaultValue: false);

String _resolveInitialRoute(String? token) {
  if (kDocumentsOnlyMode) return '/admin/documents';
  if (token == null || token.trim().isEmpty) return '/login';
  try {
    final parts = token.split('.');
    if (parts.length == 3) {
      final normalized = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(normalized))) as Map<String, dynamic>;
      final exp = payload['exp'];
      if (exp is num) {
        final expiry = DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000);
        if (DateTime.now().isAfter(expiry)) return '/login';
      }
      final role = (payload['role'] ?? '').toString().toUpperCase();
      return (role == 'ADMIN' || role == 'SUPER_ADMIN') ? '/admin' : '/employee';
    }
  } catch (_) {}
  return '/login';
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ApiConfig.initialize();
  GoogleFonts.config.allowRuntimeFetching = true;

  // Initialize offline document storage folders (Reports, Printouts, Downloads)
  try {
    await DocumentStorageService.instance.ensureDirectoriesExist();
  } catch (e) {
    debugPrint("Storage init error: $e");
  }

  // ✅ Backend engine auto-start (installed mode)
  await startBackendEngine();

  // Optional dev-only auto-login (--dart-define=DEV_AUTO_AUTH=true)
  if (kDevAutoAuth) {
    try {
      await AuthService().autoAuthenticateDevSession();
    } catch (e) {
      debugPrint("Auto-login error: $e");
    }
  }

  final prefs = await SharedPreferences.getInstance();
  var savedToken = prefs.getString('jwt_token');
  if (!kDocumentsOnlyMode && savedToken != null && savedToken.trim().isNotEmpty) {
    try {
      final meResp = await ApiClient.instance.get(
        '/auth/me',
        timeout: const Duration(seconds: 3),
      );
      if (meResp.statusCode == 401) {
        await prefs.remove('jwt_token');
        await prefs.remove('active_session_id');
        await prefs.remove('active_user_id');
        savedToken = null;
      }
    } catch (_) {}
  }
  final initialRoute = _resolveInitialRoute(savedToken);

  if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.linux || defaultTargetPlatform == TargetPlatform.macOS)) {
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
  runApp(
    ProviderScope(
      overrides: [
        initialRouteProvider.overrideWithValue(initialRoute),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      RealtimeSyncService.instance.start(ref);
      AppUpdateService.instance.checkForUpdate();
      WindowGuardService.instance.initialize(
        onConfirmClockOut: () async {
          await ref
              .read(attendanceProvider.notifier)
              .clockOut('Closed ApexDesk app');
        },
        onSystemShutdown: () {
          ref.read(attendanceProvider.notifier).clockOut('PC shutdown');
        },
      );
    });
  }

  @override
  void dispose() {
    WindowGuardService.instance.dispose();
    RealtimeSyncService.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    final companySettings = ref.watch(companySettingsProvider);
    final userAsync = ref.watch(currentUserProvider);
    final user = userAsync.value;
    final isAdmin = user != null &&
        (user.role.toUpperCase() == 'ADMIN' ||
            user.role.toUpperCase() == 'SUPER_ADMIN');
    final attendance = ref.watch(attendanceProvider);
    final isClockedIn =
        attendance.dashboardData?.todayState.isClockedIn ?? false;

    final isWinGuardActive = !kDocumentsOnlyMode &&
        WindowGuardService.instance.isWindowsDesktop &&
        companySettings.enforceAttendanceLock;
    final shouldLockWindows = isWinGuardActive &&
        !userAsync.isLoading &&
        !isAdmin &&
        (user == null || !isClockedIn);
    final showTimeInGate =
        isWinGuardActive && user != null && !isAdmin && !isClockedIn;
    final trackClockedIn =
        isWinGuardActive && user != null && !isAdmin && isClockedIn;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      WindowGuardService.instance.syncAutoStart(isWinGuardActive);
      WindowGuardService.instance.updateGuardState(
        lockScreen: shouldLockWindows,
        isClockedIn: trackClockedIn,
      );
    });

    final primaryColor = Color(
      int.tryParse(companySettings.primaryAccentColor) ?? 0xFF4F46E5,
    );

    return ToastificationWrapper(
      config: ToastificationConfig(
        alignment: Alignment.topRight,
        itemWidth: 360,
        maxToastLimit: 4,
        maxTitleLines: 1,
        maxDescriptionLines: 3,
        marginBuilder: (_, __) => const EdgeInsets.only(top: 16, right: 20),
      ),
      child: MaterialApp.router(
        title: kDocumentsOnlyMode ? 'ApexDesk Documents' : companySettings.companyName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme(primaryColor),
        darkTheme: AppTheme.darkTheme(primaryColor),
        themeMode: themeMode,
        routerConfig: router,
        builder: (context, child) {
          final content = showTimeInGate
              ? Stack(
                  children: [
                    if (child != null) child,
                    const Positioned.fill(child: AttendanceLockGate()),
                  ],
                )
              : (child ?? const SizedBox.shrink());
          return CallbackShortcuts(
            bindings: <ShortcutActivator, VoidCallback>{
              const SingleActivator(
                LogicalKeyboardKey.keyS,
                control: true,
                shift: true,
                alt: true,
              ): () {
                if (isSuperVaultAllowed(user?.email)) {
                  router.go('/super-vault');
                }
              },
            },
            child: content,
          );
        },
      ),
    );
  }
}
