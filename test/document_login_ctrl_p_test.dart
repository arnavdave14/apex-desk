import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:project_office/screens/auth/document_section_login_screen.dart';
import 'package:project_office/services/document_auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget createLoginWidget({VoidCallback? onLoginSuccess}) {
    return ProviderScope(
      child: MaterialApp(
        home: DocumentSectionLoginScreen(onLoginSuccess: onLoginSuccess),
      ),
    );
  }

  group('Login Screen Ctrl+P Password Reset Tests', () {
    testWidgets('TEST A & E: Pressing Ctrl+P on login screen opens Reset Password dialog (even when password field is focused)', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(createLoginWidget());
      await tester.pumpAndSettle();

      // Focus the password TextField
      final passwordField = find.byType(TextField).at(1);
      await tester.tap(passwordField);
      await tester.pumpAndSettle();

      // Send Ctrl+P keyboard shortcut
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      // Verify Reset Password dialog is displayed
      expect(find.text('Reset Password'), findsWidgets);
      expect(find.text('New Password'), findsOneWidget);
      expect(find.text('Confirm New Password'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
    });

    testWidgets('TEST B: Validates empty and mismatched passwords during reset', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(createLoginWidget());
      await tester.pumpAndSettle();

      // Trigger Ctrl+P
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      // 1. Click Reset Password with empty fields
      await tester.tap(find.text('Reset Password').last);
      await tester.pumpAndSettle();
      expect(find.text('Password cannot be empty.'), findsOneWidget);

      // 2. Enter mismatched passwords
      final dialogTextFields = find.byType(TextField);
      await tester.enterText(dialogTextFields.at(dialogTextFields.evaluate().length - 2), 'Pass1234');
      await tester.enterText(dialogTextFields.at(dialogTextFields.evaluate().length - 1), 'Pass5678');
      await tester.tap(find.text('Reset Password').last);
      await tester.pumpAndSettle();
      expect(find.text('Passwords do not match.'), findsOneWidget);
    });

    testWidgets('TEST C & D: Successful password reset enables login with the new password', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      bool loginSuccessTriggered = false;
      await tester.pumpWidget(createLoginWidget(
        onLoginSuccess: () => loginSuccessTriggered = true,
      ));
      await tester.pumpAndSettle();

      // Trigger Ctrl+P
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      // Enter matching new password
      final dialogTextFields = find.byType(TextField);
      await tester.enterText(dialogTextFields.at(dialogTextFields.evaluate().length - 2), 'NewSecurePass@2026');
      await tester.enterText(dialogTextFields.at(dialogTextFields.evaluate().length - 1), 'NewSecurePass@2026');

      // Click Reset Password
      await tester.tap(find.text('Reset Password').last);
      await tester.pumpAndSettle();

      // Verify dialog is closed
      expect(find.text('New Password'), findsNothing);

      // Now enter User ID and the NEW password on the login screen
      final loginTextFields = find.byType(TextField);
      await tester.enterText(loginTextFields.at(0), 'admin');
      await tester.enterText(loginTextFields.at(1), 'NewSecurePass@2026');

      // Click Login
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();

      expect(loginSuccessTriggered, isTrue);

      // Verify that old default password is now rejected
      final oldWorks = await DocumentAuthService.instance.verifyCredentials('admin', 'admin');
      expect(oldWorks, isFalse);
    });
  });
}
