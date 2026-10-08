import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:project_office/widgets/dialogs/license_info_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget createDialogWidget() {
    return const ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: LicenseInfoDialog(),
        ),
      ),
    );
  }

  group('LicenseInfoDialog Widget Tests', () {
    testWidgets('Renders License Information title and Close button', (WidgetTester tester) async {
      await tester.pumpWidget(createDialogWidget());
      await tester.pumpAndSettle();

      // Title
      expect(find.text('Document Section License'), findsOneWidget);

      // Close Button
      expect(find.text('Close'), findsOneWidget);
    });
  });
}
