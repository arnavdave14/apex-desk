import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:window_manager/window_manager.dart';
import 'services/auth_service.dart';
import 'theme/app_theme.dart';
import 'utils/app_router.dart';
import 'providers/settings_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = true;

  // Auto-login to Admin Dashboard
  try {
    await AuthService().autoAuthenticateDevSession();
  } catch (e) {
    debugPrint("Auto-login error: $e");
  }

  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)){
    await windowManager.ensureInitialized();
    const WindowOptions windowOptions = WindowOptions(
      size: Size(1280, 800),
      minimumSize: Size(1024, 600),
      center: true,
      backgroundColor: Colors.transparent,
      skipTaskbar: false,
      titleBarStyle: TitleBarStyle.normal,
      title: 'Office Management System',
    );
    windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    }
  );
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
      title: companySettings.companyName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(primaryColor),
      darkTheme: AppTheme.darkTheme(primaryColor),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
