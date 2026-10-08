import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:project_office/screens/auth/document_section_activation_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget createActivationWidget({VoidCallback? onActivationSuccess}) {
    return ProviderScope(
      child: MaterialApp(
        home: DocumentSectionActivationScreen(
          onActivationSuccess: onActivationSuccess,
        ),
      ),
    );
  }

  group('DocumentSectionActivationScreen Widget Tests', () {
    testWidgets('Renders all required activation screen components', (WidgetTester tester) async {
      await tester.pumpWidget(createActivationWidget());
      await tester.pumpAndSettle();

      // Heading & Title
      expect(find.text('Document Section Activation'), findsOneWidget);
      expect(find.textContaining('This machine requires a valid license key'), findsOneWidget);

      // Machine ID label and Copy Button
      expect(find.text('Machine ID'), findsOneWidget);
      expect(find.text('Copy ID'), findsOneWidget);

      // License Key input field
      expect(find.text('License Key'), findsOneWidget);
      expect(find.textContaining('Paste License Key here'), findsOneWidget);

      // Action Buttons
      expect(find.text('Activate'), findsOneWidget);
      expect(find.text('Import License File (.apexlic)'), findsOneWidget);

      // Joshi Scale Branding
      expect(find.text('JOSHI SCALE'), findsOneWidget);
      expect(find.text('WEIGHING TRUST SINCE 1960'), findsOneWidget);
    });

    testWidgets('Displays error message on empty license key submission', (WidgetTester tester) async {
      await tester.pumpWidget(createActivationWidget());
      await tester.pumpAndSettle();

      // Click Activate without entering key
      await tester.tap(find.text('Activate'));
      await tester.pumpAndSettle();

      expect(find.text('Please enter or paste a license key.'), findsOneWidget);
    });

    testWidgets('Displays error message on invalid license key', (WidgetTester tester) async {
      await tester.pumpWidget(createActivationWidget());
      await tester.pumpAndSettle();

      // Enter invalid key
      await tester.enterText(find.byType(TextField), 'INVALID_TEST_KEY_999');
      await tester.tap(find.text('Activate'));
      await tester.pumpAndSettle();

      expect(find.text('Invalid license format.'), findsOneWidget);
    });
  });
}
