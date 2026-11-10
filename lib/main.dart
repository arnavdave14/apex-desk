import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:toastification/toastification.dart';
import 'package:window_manager/window_manager.dart';
import 'services/auth_service.dart';
import 'services/backend_engine_service.dart';
import 'theme/app_theme.dart';
import 'utils/app_router.dart';
import 'providers/settings_provider.dart';
import 'services/document_storage_service.dart';

const bool kDocumentsOnlyMode = bool.fromEnvironment('DOCUMENTS_ONLY', defaultValue: false);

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
  await startBackendEngine();

  // Auto-login enabled for dev/admin panel access
  try {
    await AuthService().autoAuthenticateDevSession();
  } catch (e) {
    debugPrint("Auto-login error: $e");
  }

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
      ),
    );
  }
}
