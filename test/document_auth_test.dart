import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:project_office/services/document_auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('DocumentAuthService Unit Tests', () {
    test('SHA-256 password hashing returns deterministic hash', () {
      final auth = DocumentAuthService.instance;
      final hash1 = auth.hashPassword('admin');
      final hash2 = auth.hashPassword('admin');
      final hash3 = auth.hashPassword('different');

      expect(hash1, equals(hash2));
      expect(hash1, isNot(equals(hash3)));
      expect(hash1.length, equals(64)); // 64 hex characters for SHA-256
    });

    test('Initial default credentials work for admin', () async {
      SharedPreferences.setMockInitialValues({});
      final auth = DocumentAuthService.instance;

      final result = await auth.verifyCredentials('admin', 'admin');
      expect(result, true);
    });

    test('Initial default credentials work for admin123 fallback', () async {
      SharedPreferences.setMockInitialValues({});
      final auth = DocumentAuthService.instance;

      final result = await auth.verifyCredentials('admin', 'admin123');
      expect(result, true);
    });

    test('Incorrect credentials reject authentication', () async {
      SharedPreferences.setMockInitialValues({});
      final auth = DocumentAuthService.instance;

      final resultWrong = await auth.verifyCredentials('admin', 'wrong_pass');
      expect(resultWrong, false);

      final resultUser = await auth.verifyCredentials('wrong_user', 'admin');
      expect(resultUser, false);
    });

    test('Password update replaces old credentials securely', () async {
      SharedPreferences.setMockInitialValues({});
      final auth = DocumentAuthService.instance;

      // Initially 'admin' works
      expect(await auth.verifyCredentials('admin', 'admin'), true);

      // Update password to 'NewSecret#2026'
      final updated = await auth.updatePassword('NewSecret#2026');
      expect(updated, true);

      // Old password no longer works
      expect(await auth.verifyCredentials('admin', 'admin'), false);
      expect(await auth.verifyCredentials('admin', 'admin123'), false);

      // New password works
      expect(await auth.verifyCredentials('admin', 'NewSecret#2026'), true);
    });

    test('Empty credentials reject authentication', () async {
      SharedPreferences.setMockInitialValues({});
      final auth = DocumentAuthService.instance;

      expect(await auth.verifyCredentials('', 'admin'), false);
      expect(await auth.verifyCredentials('admin', ''), false);
      expect(await auth.verifyCredentials('', ''), false);
    });
  });
}
