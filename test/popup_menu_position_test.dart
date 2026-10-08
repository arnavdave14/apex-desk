import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:project_office/models/today_task_model.dart';
import 'package:project_office/models/user_model.dart';
import 'package:project_office/providers/auth_provider.dart';
import 'package:project_office/providers/today_tasks_provider.dart';
import 'package:project_office/widgets/dashboard/action_center_section.dart';
import 'package:project_office/widgets/dashboard/dialogs/task_details_dialog.dart';
import 'package:project_office/widgets/dashboard/today_tasks_section.dart';

void main() {
  final adminUser = UserModel(
    uid: 'admin01',
    email: 'admin@apexdesk.com',
    name: 'Admin User',
    role: 'Admin',
  );

  final today = DateTime.now();

  final testTask = TodayTask(
    id: 999,
    title: 'Delegated Desktop Task',
    description: 'Task for testing desktop layout geometry',
    priority: 'High',
    status: 'Pending',
    taskType: 'Employee',
    assignedTo: 'emp02',
    assignedEmployeeName: 'Pooja Verma',
    createdBy: 'admin01',
    taskDate: today,
    createdAt: today,
    updatedAt: today,
  );

  Widget buildDesktopDashboard({required double width, required double height}) {
    return ProviderScope(
      overrides: [
        currentUserProvider.overrideWith((ref) {
          final notifier = CurrentUserNotifier(ref.watch(authServiceProvider));
          notifier.updateUserLocally(adminUser);
          return notifier;
        }),
        todayTasksProvider.overrideWith((ref) {
          final notifier = TodayTasksNotifier(ref);
          notifier.state = [testTask];
          return notifier;
        }),
        todayTasksSelectedDateProvider.overrideWith((ref) => today),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              height: height,
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 1,
                    child: TodayTasksSection(),
                  ),
                  SizedBox(width: 24),
                  Expanded(
                    flex: 1,
                    child: ActionCenterSection(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  group('Desktop Task Row & Dialog Verification', () {
    testWidgets('PopupMenuButton is removed from TodayTasksSection and row click cleanly opens TaskDetailsDialog at 1280px viewport', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(buildDesktopDashboard(width: 1200, height: 400));
      await tester.pumpAndSettle();

      final todayTasksFinder = find.byType(TodayTasksSection);
      final actionCenterFinder = find.byType(ActionCenterSection);

      expect(todayTasksFinder, findsOneWidget);
      expect(actionCenterFinder, findsOneWidget);

      // Verify PopupMenuButton is completely removed
      expect(find.byType(PopupMenuButton<String>), findsNothing);

      // Tap task row to open TaskDetailsDialog
      await tester.tap(find.text('Delegated Desktop Task'));
      await tester.pumpAndSettle();

      // Verify dialog is open and cleanly rendered
      expect(find.byType(TaskDetailsDialog), findsOneWidget);
      expect(find.text('Task for testing desktop layout geometry'), findsOneWidget);
    });

    testWidgets('PopupMenuButton is removed and row click opens TaskDetailsDialog at 1920px viewport', (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(buildDesktopDashboard(width: 1800, height: 400));
      await tester.pumpAndSettle();

      final todayTasksFinder = find.byType(TodayTasksSection);
      final actionCenterFinder = find.byType(ActionCenterSection);

      expect(todayTasksFinder, findsOneWidget);
      expect(actionCenterFinder, findsOneWidget);

      expect(find.byType(PopupMenuButton<String>), findsNothing);

      await tester.tap(find.text('Delegated Desktop Task'));
      await tester.pumpAndSettle();

      expect(find.byType(TaskDetailsDialog), findsOneWidget);
    });
  });
}
