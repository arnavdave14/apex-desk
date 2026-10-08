import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:project_office/widgets/dialogs/change_password_dialog.dart';
import 'package:project_office/services/document_auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget createDialogWidget() {
    return const ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: ChangePasswordDialog(),
        ),
      ),
    );
  }

  group('ChangePasswordDialog Widget Tests', () {
    testWidgets('Renders Change Password title and required fields only', (WidgetTester tester) async {
      await tester.pumpWidget(createDialogWidget());
      await tester.pumpAndSettle();

      // Title
      expect(find.text('Change Password'), findsOneWidget);

      // New Password field
      expect(find.text('New Password'), findsOneWidget);
      expect(find.text('Enter new password'), findsOneWidget);

      // Confirm New Password field
      expect(find.text('Confirm New Password'), findsOneWidget);
      expect(find.text('Confirm new password'), findsOneWidget);

      // Buttons
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Update'), findsOneWidget);

      // Current Password field should NOT exist
      expect(find.text('Current Password'), findsNothing);
    });

    testWidgets('Rejects empty password with validation message', (WidgetTester tester) async {
      await tester.pumpWidget(createDialogWidget());
      await tester.pumpAndSettle();

      // Click Update without typing password
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();

      expect(find.text('Password cannot be empty.'), findsOneWidget);
    });

    testWidgets('Rejects mismatched passwords with "Passwords do not match."', (WidgetTester tester) async {
      await tester.pumpWidget(createDialogWidget());
      await tester.pumpAndSettle();

      // Enter mismatched passwords
      await tester.enterText(find.byType(TextField).at(0), 'Password123');
      await tester.enterText(find.byType(TextField).at(1), 'Different123');

      // Click Update
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();

      expect(find.text('Passwords do not match.'), findsOneWidget);
    });

    testWidgets('Successfully updates password when matching', (WidgetTester tester) async {
      await tester.pumpWidget(createDialogWidget());
      await tester.pumpAndSettle();

      // Enter matching passwords
      await tester.enterText(find.byType(TextField).at(0), 'MyNewSecret#2026');
      await tester.enterText(find.byType(TextField).at(1), 'MyNewSecret#2026');

      // Click Update
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();

      // Verify stored password hash was updated
      final verifyNew = await DocumentAuthService.instance.verifyCredentials('admin', 'MyNewSecret#2026');
      expect(verifyNew, true);
    });
  });
}
