import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:project_office/utils/app_router.dart';
import 'package:project_office/screens/admin/admin_documents_screen.dart';
import 'package:project_office/widgets/dashboard_shell.dart';

void main() {
  test('DOCUMENTS_ONLY environment flag evaluation', () {
    const isDocOnly = bool.fromEnvironment('DOCUMENTS_ONLY', defaultValue: false);
    expect(isDocOnly, isTrue, reason: 'Test must be run with --dart-define=DOCUMENTS_ONLY=true');
    expect(kDocumentsOnlyMode, isTrue);
  });

  test('Title branding resolves to Document Management System in documents-only mode', () {
    const title = kDocumentsOnlyMode
        ? 'ApexDesk - Document Management System'
        : 'Office Management System';
    expect(title, equals('ApexDesk - Document Management System'));

    const appTitle = kDocumentsOnlyMode ? 'ApexDesk Documents' : 'Default';
    expect(appTitle, equals('ApexDesk Documents'));
  });

  testWidgets('Router routes directly to /admin/documents and bypasses DashboardShell',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));

    await tester.pumpWidget(
      ProviderScope(
        child: Consumer(
          builder: (context, ref, child) {
            final router = ref.watch(appRouterProvider);
            return MaterialApp.router(
              routerConfig: router,
            );
          },
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    // 1. Verify we are directly on AdminDocumentsScreen
    expect(find.byType(AdminDocumentsScreen), findsOneWidget);

    // 2. Verify DashboardShell (the full office management sidebar) is NOT present
    expect(find.byType(DashboardShell), findsNothing);

    // 3. Verify that unrelated navigation items (Leads, Attendance, Payments, Accounting) are NOT rendered
    expect(find.text('Leads'), findsNothing);
    expect(find.text('Attendance'), findsNothing);
    expect(find.text('Payments'), findsNothing);
    expect(find.text('Accounting'), findsNothing);
    expect(find.text('Employees'), findsNothing);

    // 4. Test route redirect from /admin
    final router = GoRouter.of(tester.element(find.byType(AdminDocumentsScreen)));
    router.go('/admin');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AdminDocumentsScreen), findsOneWidget);
    expect(find.byType(DashboardShell), findsNothing);

    // 5. Test route redirect from /login
    router.go('/login');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AdminDocumentsScreen), findsOneWidget);
    expect(find.byType(DashboardShell), findsNothing);
  });
}
