import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:project_office/models/today_task_model.dart';
import 'package:project_office/models/user_model.dart';
import 'package:project_office/providers/auth_provider.dart';
import 'package:project_office/providers/today_tasks_provider.dart';
import 'package:project_office/widgets/dashboard/today_tasks_section.dart';
import 'package:project_office/widgets/dashboard/dialogs/task_details_dialog.dart';
import 'package:project_office/widgets/tasks/task_date_navigator.dart';
import 'package:project_office/widgets/tasks/task_row_item.dart';

void main() {
  final adminUser = UserModel(
    uid: 'admin01',
    email: 'admin@apexdesk.com',
    name: 'Chief Admin',
    role: 'Admin',
  );

  final today = DateTime.now();
  final yesterday = today.subtract(const Duration(days: 1));
  final futureDate = today.add(const Duration(days: 5));

  final testTasks = [
    TodayTask(
      id: 101,
      title: 'Admin Personal Task 1',
      description: 'Personal task created by Admin',
      priority: 'High',
      status: 'Pending',
      taskType: 'Personal',
      taskDate: today,
      createdAt: today,
      updatedAt: today,
    ),
    TodayTask(
      id: 102,
      title: 'Delegated Task to Pooja',
      description: 'Assigned by Admin to Employee',
      priority: 'Urgent',
      status: 'In Progress',
      taskType: 'Employee',
      assignedTo: 'emp02',
      assignedEmployeeName: 'Pooja Verma',
      createdBy: 'admin01',
      taskDate: today,
      createdAt: today,
      updatedAt: today,
    ),
    TodayTask(
      id: 103,
      title: 'Overdue Task Yesterday',
      description: 'Overdue task from yesterday',
      priority: 'Medium',
      status: 'Pending',
      taskType: 'Personal',
      taskDate: yesterday,
      createdAt: yesterday,
      updatedAt: yesterday,
    ),
    TodayTask(
      id: 104,
      title: 'Future Task Next Week',
      description: 'Scheduled for future date',
      priority: 'Low',
      status: 'Pending',
      taskType: 'Personal',
      taskDate: futureDate,
      createdAt: today,
      updatedAt: today,
    ),
  ];

  Widget buildAdminTestWidget({
    List<TodayTask>? initialTasks,
    DateTime? selectedDate,
  }) {
    return ProviderScope(
      overrides: [
        currentUserProvider.overrideWith((ref) {
          final notifier = CurrentUserNotifier(ref.watch(authServiceProvider));
          notifier.updateUserLocally(adminUser);
          return notifier;
        }),
        todayTasksProvider.overrideWith((ref) {
          final notifier = TodayTasksNotifier(ref);
          if (initialTasks != null) {
            notifier.state = initialTasks;
          }
          return notifier;
        }),
        todayTasksSelectedDateProvider.overrideWith((ref) => selectedDate ?? today),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 500,
            height: 400,
            child: TodayTasksSection(),
          ),
        ),
      ),
    );
  }

  group("Phase 5 Admin Today's Tasks UX & Architecture Tests", () {
    testWidgets('1. Admin Today Tasks card renders canonical Header, Date Navigator, Tabs, and TaskRowItems', (tester) async {
      await tester.pumpWidget(buildAdminTestWidget(initialTasks: testTasks));
      await tester.pumpAndSettle();

      // Card Title & Date Navigator
      expect(find.text("Today's Tasks"), findsOneWidget);
      expect(find.byType(TaskDateNavigator), findsOneWidget);

      // Tabs: Personal Tasks & Assigned Tasks
      expect(find.text('Personal Tasks'), findsOneWidget);
      expect(find.text('Assigned Tasks'), findsOneWidget);

      // Lightweight text action: Add Task (Admin only), Workspace removed
      expect(find.text('Add Task'), findsOneWidget);
      expect(find.text('Workspace'), findsNothing);

      // In default Personal Tasks tab: only personal tasks rendered
      expect(find.byType(TaskRowItem), findsWidgets);
      expect(find.text('Admin Personal Task 1'), findsOneWidget);
      expect(find.text('Delegated Task to Pooja'), findsNothing);

      // Switch to Assigned Tasks tab: only assigned tasks rendered
      await tester.tap(find.text('Assigned Tasks'));
      await tester.pumpAndSettle();

      expect(find.text('Delegated Task to Pooja'), findsOneWidget);
      expect(find.text('Admin Personal Task 1'), findsNothing);
    });

    testWidgets('2. Future task dates are excluded from today active execution list', (tester) async {
      await tester.pumpWidget(buildAdminTestWidget(initialTasks: testTasks));
      await tester.pumpAndSettle();

      // Future task next week must NOT appear in today's execution list
      expect(find.text('Future Task Next Week'), findsNothing);
    });

    testWidgets('3. Work date strictly filters tasks without carry-over', (tester) async {
      await tester.pumpWidget(buildAdminTestWidget(initialTasks: testTasks));
      await tester.pumpAndSettle();

      // Today's view must strictly show tasks for today, NOT yesterday's task
      expect(find.text('Admin Personal Task 1'), findsOneWidget);
      expect(find.text('Overdue Task Yesterday'), findsNothing);
    });

    testWidgets('3b. Viewing yesterday shows yesterday tasks and excludes today tasks', (tester) async {
      await tester.pumpWidget(buildAdminTestWidget(initialTasks: testTasks, selectedDate: yesterday));
      await tester.pumpAndSettle();

      expect(find.text('Overdue Task Yesterday'), findsOneWidget);
      expect(find.text('Admin Personal Task 1'), findsNothing);
    });

    testWidgets('4. Admin can tap Add Task text action to launch role-aware dialog', (tester) async {
      await tester.pumpWidget(buildAdminTestWidget(initialTasks: testTasks));
      await tester.pumpAndSettle();

      // Tap lightweight + Add Task
      await tester.ensureVisible(find.text('Add Task'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Task'));
      await tester.pumpAndSettle();

      // Verify Add Task dialog opens with Admin ASSIGN TO selector
      expect(find.text('ASSIGN TO'), findsOneWidget);
    });

    testWidgets('5. Task row contains assignment context and no status/priority; details dialog displays assignment info', (tester) async {
      await tester.pumpWidget(buildAdminTestWidget(initialTasks: testTasks));
      await tester.pumpAndSettle();

      // Row displays clean assignment context in Personal tab
      expect(find.textContaining('Personal Task \u00B7 '), findsAtLeastNWidgets(1));

      // Switch to Assigned Tasks tab for delegated task
      await tester.tap(find.text('Assigned Tasks'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Assigned to \u00B7 Pooja Verma'), findsOneWidget);

      // Row must NOT display Status or Priority
      expect(find.text('Incomplete'), findsNothing);
      expect(find.text('In Progress'), findsNothing);
      expect(find.text('High'), findsNothing);
      expect(find.text('Medium'), findsNothing);

      // Tap on Delegated Task to Pooja to view assignment details in TaskDetailsDialog
      await tester.tap(find.text('Delegated Task to Pooja'));
      await tester.pumpAndSettle();

      expect(find.text('Assigned To'), findsOneWidget);
      expect(find.text('Pooja Verma'), findsOneWidget);
      expect(find.text('Priority'), findsNothing);
      expect(find.text('Status'), findsNothing);
    });

    testWidgets('6. Admin viewing employee-assigned task sees details & edit, but NOT Mark as Complete', (tester) async {
      await tester.pumpWidget(buildAdminTestWidget(initialTasks: testTasks));
      await tester.pumpAndSettle();

      // Switch to Assigned Tasks tab
      await tester.tap(find.text('Assigned Tasks'));
      await tester.pumpAndSettle();

      // Click on Delegated Task to Pooja row
      await tester.tap(find.text('Delegated Task to Pooja'));
      await tester.pumpAndSettle();

      // Details dialog should be open
      expect(find.text('Description'), findsOneWidget);
      expect(find.text('Assigned by Admin to Employee'), findsOneWidget);
      expect(find.text('Assigned To'), findsOneWidget);
      expect(find.text('Pooja Verma'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      // Admin MUST NOT see completion action for employee-assigned task
      expect(find.text('Mark as Complete'), findsNothing);
    });

    testWidgets('7. Admin viewing personal task sees Mark as Complete and Edit/Delete via blank row click', (tester) async {
      await tester.pumpWidget(buildAdminTestWidget(initialTasks: testTasks));
      await tester.pumpAndSettle();

      // Click on blank area of Admin Personal Task 1 row
      final taskFinder = find.ancestor(of: find.text('Admin Personal Task 1'), matching: find.byType(TaskRowItem));
      final taskRight = tester.getTopRight(taskFinder);
      final taskCenter = tester.getCenter(taskFinder);
      await tester.tapAt(Offset(taskRight.dx - 20, taskCenter.dy));
      await tester.pumpAndSettle();

      // Admin personal task MUST expose Mark as Complete
      expect(find.text('Admin Personal Task 1'), findsNWidgets(2)); // row + dialog
      expect(find.text('Mark as Complete'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
    });

    testWidgets('8. Admin viewing completed employee task does NOT see Mark as Incomplete', (tester) async {
      final completedEmployeeTask = TodayTask(
        id: 105,
        title: 'Completed Delegation',
        description: 'Finished work by employee',
        priority: 'Medium',
        status: 'Completed',
        taskType: 'Employee',
        assignedTo: 'emp02',
        assignedEmployeeName: 'Pooja Verma',
        createdBy: 'admin01',
        taskDate: today,
        createdAt: today,
        updatedAt: today,
      );

      await tester.pumpWidget(buildAdminTestWidget(initialTasks: [completedEmployeeTask]));
      await tester.pumpAndSettle();

      // Switch to Assigned Tasks tab
      await tester.tap(find.text('Assigned Tasks'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Completed Delegation'));
      await tester.pumpAndSettle();

      // Admin MUST NOT see Mark as Incomplete for completed employee task
      expect(find.text('Mark as Incomplete'), findsNothing);
      expect(find.text('Edit'), findsOneWidget);
    });

    testWidgets('9. PopupMenuButton is completely removed from task row; dialog provides management actions', (tester) async {
      await tester.pumpWidget(buildAdminTestWidget(initialTasks: testTasks));
      await tester.pumpAndSettle();

      // PopupMenuButton is no longer rendered in any row
      expect(find.byType(PopupMenuButton<String>), findsNothing);

      // Blank area click opens TaskDetailsDialog for actions
      final taskFinder = find.ancestor(of: find.text('Admin Personal Task 1'), matching: find.byType(TaskRowItem));
      final taskRight = tester.getTopRight(taskFinder);
      final taskCenter = tester.getCenter(taskFinder);
      await tester.tapAt(Offset(taskRight.dx - 20, taskCenter.dy));
      await tester.pumpAndSettle();

      expect(find.text('Mark as Complete'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.byTooltip('Delete Task'), findsOneWidget);
    });

    testWidgets('10. Clicking task title on personal task toggles completion and does NOT open TaskDetailsDialog', (tester) async {
      await tester.pumpWidget(buildAdminTestWidget(initialTasks: testTasks));
      await tester.pumpAndSettle();

      // Tap on title of Admin Personal Task 1
      await tester.tap(find.text('Admin Personal Task 1'));
      await tester.pumpAndSettle();

      // Dialog MUST NOT open
      expect(find.byType(TaskDetailsDialog), findsNothing);
    });

    testWidgets('11. Polished row metadata formatting, alignment, long text, and narrow desktop width robustness', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final varietyTasks = [
        TodayTask(
          id: 201,
          title: 'Admin Personal Task Short',
          description: 'Short task',
          priority: 'Medium',
          status: 'Incomplete',
          taskType: 'Personal',
          createdAt: DateTime(2026, 9, 18, 10, 35),
          updatedAt: DateTime(2026, 9, 18, 10, 35),
          taskDate: today,
        ),
        TodayTask(
          id: 202,
          title: 'Prepare Monthly Report with very long title that spans across desktop',
          description: 'Long title task',
          priority: 'High',
          status: 'Incomplete',
          taskType: 'Employee',
          assignedTo: 'emp99',
          assignedEmployeeName: 'Dr. Christopher Alexander Montgomery-Wellington III',
          createdAt: DateTime(2026, 9, 18, 10, 35),
          assignedAt: DateTime(2026, 9, 18, 10, 35),
          updatedAt: DateTime(2026, 9, 18, 10, 35),
          taskDate: today,
        ),
      ];

      await tester.pumpWidget(buildAdminTestWidget(initialTasks: varietyTasks));
      await tester.pumpAndSettle();

      // Check format: Personal Task · 10:35 AM in Personal tab
      expect(find.text('Personal Task \u00B7 10:35 AM'), findsOneWidget);

      // Switch to Assigned Tasks tab to check assigned task metadata
      await tester.tap(find.text('Assigned Tasks'));
      await tester.pumpAndSettle();

      // Check assigned task metadata presence
      expect(find.textContaining('Assigned to \u00B7 Dr. Christopher'), findsOneWidget);

      // Verify no RenderFlex overflow
      expect(tester.takeException(), isNull);
    });

    testWidgets('12. Privacy: Employee personal task is strictly hidden from Admin Today Tasks card', (tester) async {
      final mixedTasks = [
        TodayTask(
          id: 301,
          title: 'Admin Personal Task',
          taskType: 'Personal',
          createdBy: 'admin01',
          taskDate: today,
          createdAt: DateTime(2026, 9, 18, 9, 0),
          updatedAt: DateTime(2026, 9, 18, 9, 0),
        ),
        TodayTask(
          id: 302,
          title: 'Employee Secret Personal Task',
          taskType: 'Personal',
          assignedTo: 'emp05',
          createdBy: 'emp05',
          assignedEmployeeName: 'Sneha Sharma',
          taskDate: today,
          createdAt: DateTime(2026, 9, 18, 9, 30),
          updatedAt: DateTime(2026, 9, 18, 9, 30),
        ),
        TodayTask(
          id: 303,
          title: 'Delegated Task to Sneha',
          taskType: 'Employee',
          assignedTo: 'emp05',
          assignedEmployeeName: 'Sneha Sharma',
          createdBy: 'admin01',
          assignedAt: DateTime(2026, 9, 18, 10, 0),
          taskDate: today,
          createdAt: DateTime(2026, 9, 18, 10, 0),
          updatedAt: DateTime(2026, 9, 18, 10, 0),
        ),
      ];

      await tester.pumpWidget(buildAdminTestWidget(initialTasks: mixedTasks));
      await tester.pumpAndSettle();

      // Admin personal task MUST be visible in Personal Tasks tab
      expect(find.text('Admin Personal Task'), findsOneWidget);
      expect(find.text('Delegated Task to Sneha'), findsNothing);

      // Switch to Assigned Tasks tab
      await tester.tap(find.text('Assigned Tasks'));
      await tester.pumpAndSettle();

      // Delegated task MUST be visible
      expect(find.text('Delegated Task to Sneha'), findsOneWidget);
      expect(find.text('Admin Personal Task'), findsNothing);

      // Employee private personal task MUST NOT be visible to Admin on either tab!
      expect(find.text('Employee Secret Personal Task'), findsNothing);
      await tester.tap(find.text('Personal Tasks'));
      await tester.pumpAndSettle();
      expect(find.text('Employee Secret Personal Task'), findsNothing);
    });

    testWidgets('13. Progress count and percentage calculated ONLY from currently selected tab', (tester) async {
      // 5 of 6 personal tasks completed (83%)
      // 3 of 5 assigned tasks completed (60%)
      final progressTasks = <TodayTask>[
        // 6 Personal tasks: 5 completed, 1 pending
        for (int i = 1; i <= 5; i++)
          TodayTask(
            id: 400 + i,
            title: 'Personal Done $i',
            taskType: 'Personal',
            status: 'Completed',
            taskDate: today,
            createdAt: today,
            updatedAt: today,
          ),
        TodayTask(
          id: 406,
          title: 'Personal Pending 6',
          taskType: 'Personal',
          status: 'Pending',
          taskDate: today,
          createdAt: today,
          updatedAt: today,
        ),
        // 5 Assigned tasks: 3 completed, 2 pending
        for (int i = 1; i <= 3; i++)
          TodayTask(
            id: 500 + i,
            title: 'Assigned Done $i',
            taskType: 'Employee',
            assignedTo: 'emp02',
            createdBy: 'admin01',
            status: 'Completed',
            assignedAt: today,
            taskDate: today,
            createdAt: today,
            updatedAt: today,
          ),
        for (int i = 4; i <= 5; i++)
          TodayTask(
            id: 500 + i,
            title: 'Assigned Pending $i',
            taskType: 'Employee',
            assignedTo: 'emp02',
            createdBy: 'admin01',
            status: 'Pending',
            assignedAt: today,
            taskDate: today,
            createdAt: today,
            updatedAt: today,
          ),
      ];

      await tester.pumpWidget(buildAdminTestWidget(initialTasks: progressTasks));
      await tester.pumpAndSettle();

      // On Personal Tasks tab:
      expect(find.text('5 of 6 completed'), findsOneWidget);
      expect(find.text('83%'), findsOneWidget);

      // Switch to Assigned Tasks tab:
      await tester.tap(find.text('Assigned Tasks'));
      await tester.pumpAndSettle();

      expect(find.text('3 of 5 completed'), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);

      // Switch back to Personal Tasks tab:
      await tester.tap(find.text('Personal Tasks'));
      await tester.pumpAndSettle();

      expect(find.text('5 of 6 completed'), findsOneWidget);
      expect(find.text('83%'), findsOneWidget);
    });

    testWidgets('14. Tabs respect work date navigation for both Personal and Assigned tabs', (tester) async {
      final multiDateTasks = [
        TodayTask(
          id: 601,
          title: 'Today Personal',
          taskType: 'Personal',
          taskDate: today,
          createdAt: today,
          updatedAt: today,
        ),
        TodayTask(
          id: 602,
          title: 'Today Assigned',
          taskType: 'Employee',
          assignedTo: 'emp02',
          createdBy: 'admin01',
          assignedAt: today,
          taskDate: today,
          createdAt: today,
          updatedAt: today,
        ),
        TodayTask(
          id: 603,
          title: 'Yesterday Personal',
          taskType: 'Personal',
          taskDate: yesterday,
          createdAt: yesterday,
          updatedAt: yesterday,
        ),
        TodayTask(
          id: 604,
          title: 'Yesterday Assigned',
          taskType: 'Employee',
          assignedTo: 'emp02',
          createdBy: 'admin01',
          assignedAt: yesterday,
          taskDate: yesterday,
          createdAt: yesterday,
          updatedAt: yesterday,
        ),
      ];

      await tester.pumpWidget(buildAdminTestWidget(initialTasks: multiDateTasks, selectedDate: yesterday));
      await tester.pumpAndSettle();

      // On Personal tab for yesterday:
      expect(find.text('Yesterday Personal'), findsOneWidget);
      expect(find.text('Today Personal'), findsNothing);

      // On Assigned tab for yesterday:
      await tester.tap(find.text('Assigned Tasks'));
      await tester.pumpAndSettle();

      expect(find.text('Yesterday Assigned'), findsOneWidget);
      expect(find.text('Today Assigned'), findsNothing);
    });
  });
}
