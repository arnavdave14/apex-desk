import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:project_office/screens/auth/document_section_login_screen.dart';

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

  group('DocumentSectionLoginScreen UI & Behavior Tests', () {
    testWidgets('Renders all reference design components', (WidgetTester tester) async {
      await tester.pumpWidget(createLoginWidget());
      await tester.pumpAndSettle();

      // Heading & Subtitle
      expect(find.text('Document Section'), findsOneWidget);
      expect(find.textContaining('Please enter your credentials'), findsOneWidget);

      // Labels & Placeholders
      expect(find.text('User ID'), findsOneWidget);
      expect(find.text('Enter your User ID'), findsOneWidget);

      expect(find.text('Password'), findsOneWidget);
      expect(find.text('Enter your password'), findsOneWidget);

      // Login Button
      expect(find.text('Login'), findsOneWidget);

      // Joshi Scale Branding
      expect(find.text('JOSHI SCALE'), findsOneWidget);
      expect(find.text('WEIGHING TRUST SINCE 1960'), findsOneWidget);
    });

    testWidgets('Shows error message on invalid credentials', (WidgetTester tester) async {
      await tester.pumpWidget(createLoginWidget());
      await tester.pumpAndSettle();

      // Enter invalid credentials
      await tester.enterText(find.byType(TextField).at(0), 'invalid_user');
      await tester.enterText(find.byType(TextField).at(1), 'wrong_password');

      // Click Login button
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();

      // Verify error message appears below login button
      expect(find.text('Invalid User ID or password.'), findsOneWidget);
    });

    testWidgets('Authenticates successfully with valid credentials', (WidgetTester tester) async {
      bool loginSuccessTriggered = false;

      await tester.pumpWidget(createLoginWidget(
        onLoginSuccess: () {
          loginSuccessTriggered = true;
        },
      ));
      await tester.pumpAndSettle();

      // Enter correct credentials ('admin' / 'admin')
      await tester.enterText(find.byType(TextField).at(0), 'admin');
      await tester.enterText(find.byType(TextField).at(1), 'admin');

      // Click Login button
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();

      expect(loginSuccessTriggered, true);
    });
  });
}
