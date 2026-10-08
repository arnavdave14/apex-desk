import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:project_office/services/document_auth_service.dart';
import 'package:project_office/providers/document_auth_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Document Session Persistence Unit Tests', () {
    test('TEST 1: Fresh installation / no session defaults to unauthenticated', () async {
      SharedPreferences.setMockInitialValues({});
      final authService = DocumentAuthService.instance;

      final hasSession = await authService.hasValidSession();
      expect(hasSession, isFalse);

      final notifier = DocumentAuthNotifier();
      // Wait for checkSavedSession
      await Future.delayed(const Duration(milliseconds: 50));
      expect(notifier.state.isAuthenticated, isFalse);
      expect(notifier.state.isChecking, isFalse);
    });

    test('TEST 2: Successful login persists session locally', () async {
      SharedPreferences.setMockInitialValues({});
      final notifier = DocumentAuthNotifier();
      await Future.delayed(const Duration(milliseconds: 50));

      final success = await notifier.login('admin', 'admin');
      expect(success, isTrue);
      expect(notifier.state.isAuthenticated, isTrue);

      final authService = DocumentAuthService.instance;
      final hasSession = await authService.hasValidSession();
      expect(hasSession, isTrue);
    });

    test('TEST 3: Normal application close simulation preserves session on next launch', () async {
      SharedPreferences.setMockInitialValues({});
      final notifier1 = DocumentAuthNotifier();
      await Future.delayed(const Duration(milliseconds: 50));

      // User logs in on first session
      await notifier1.login('admin', 'admin');
      expect(notifier1.state.isAuthenticated, isTrue);

      // Simulate app closing (Windows X) without explicit logout
      // Now a new app launch starts a new DocumentAuthNotifier:
      final notifier2 = DocumentAuthNotifier();
      // Wait for initial session check
      await Future.delayed(const Duration(milliseconds: 50));

      expect(notifier2.state.isAuthenticated, isTrue);
      expect(notifier2.state.isChecking, isFalse);
    });

    test('TEST 4: Explicit logout clears persisted session permanently', () async {
      SharedPreferences.setMockInitialValues({});
      final notifier1 = DocumentAuthNotifier();
      await Future.delayed(const Duration(milliseconds: 50));

      await notifier1.login('admin', 'admin');
      expect(notifier1.state.isAuthenticated, isTrue);

      // User explicitly clicks Logout
      await notifier1.logout();
      expect(notifier1.state.isAuthenticated, isFalse);

      // Next app launch must require login again
      final notifier2 = DocumentAuthNotifier();
      await Future.delayed(const Duration(milliseconds: 50));

      expect(notifier2.state.isAuthenticated, isFalse);
      expect(notifier2.state.isChecking, isFalse);
    });

    test('TEST 5: Expired or tampered session is cleared and rejected', () async {
      SharedPreferences.setMockInitialValues({});
      final authService = DocumentAuthService.instance;

      // Save a valid session first
      await authService.saveSession('admin');
      expect(await authService.hasValidSession(), isTrue);

      // Simulate expired session (older than 30 days)
      final prefs = await SharedPreferences.getInstance();
      final oldTime = DateTime.now().subtract(const Duration(days: 35)).millisecondsSinceEpoch;
      await prefs.setInt('doc_section_session_timestamp', oldTime);

      expect(await authService.hasValidSession(), isFalse);

      // Simulate tampered token
      await authService.saveSession('admin');
      await prefs.setString('doc_section_session_token', 'corrupted_token_data');
      expect(await authService.hasValidSession(), isFalse);
    });

    test('TEST 6: Password reset clears session so new credentials must be entered', () async {
      SharedPreferences.setMockInitialValues({});
      final authService = DocumentAuthService.instance;
      await authService.saveSession('admin');
      expect(await authService.hasValidSession(), isTrue);

      final notifier = DocumentAuthNotifier();
      // Simulate reset from unauthenticated login screen
      notifier.logout();
      await notifier.updatePassword('NewSecret#2026');

      expect(await authService.hasValidSession(), isFalse);
      expect(await authService.verifyCredentials('admin', 'NewSecret#2026'), isTrue);
    });
  });
}
