import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:project_office/models/today_task_model.dart';
import 'package:project_office/models/user_model.dart';
import 'package:project_office/providers/auth_provider.dart';
import 'package:project_office/providers/today_tasks_provider.dart';
import 'package:project_office/widgets/dashboard/dialogs/add_today_task_dialog.dart';
import 'package:project_office/widgets/dashboard/dialogs/task_details_dialog.dart';
import 'package:project_office/widgets/employee/employee_today_tasks_widget.dart';
import 'package:project_office/widgets/tasks/task_checkbox.dart';
import 'package:project_office/widgets/tasks/task_row_item.dart';

void main() {
  final employeeUser = UserModel(
    uid: 'emp02',
    employeeId: 'emp02',
    email: 'pooja@apexdesk.com',
    name: 'Pooja Verma',
    role: 'Employee',
  );

  final now = DateTime.now();
  final assignedTask = TodayTask(
    id: 201,
    title: 'Prepare September monthly report',
    description: 'Prepare September monthly report with client summaries.',
    priority: 'High',
    status: 'In Progress',
    taskType: 'Employee',
    assignedTo: 'emp02',
    assignedEmployeeName: 'Pooja Verma',
    createdBy: 'Admin',
    assignedAt: now.subtract(const Duration(hours: 3)),
    taskDate: now,
    dueDate: now,
    dueTime: '17:00',
    createdAt: now,
    updatedAt: now,
  );

  final completedTask = TodayTask(
    id: 202,
    title: 'Review Client Deck',
    description: 'Review pitch presentation.',
    priority: 'Medium',
    status: 'Completed',
    taskType: 'Employee',
    assignedTo: 'emp02',
    assignedEmployeeName: 'Pooja Verma',
    createdBy: 'Admin',
    assignedAt: now.subtract(const Duration(hours: 4)),
    taskDate: now,
    dueDate: now,
    dueTime: '18:00',
    createdAt: now,
    updatedAt: now,
  );

  Widget buildEmployeeTestWidget({required TodayTask task}) {
    return ProviderScope(
      overrides: [
        currentUserProvider.overrideWith((ref) {
          final notifier = CurrentUserNotifier(ref.watch(authServiceProvider));
          notifier.updateUserLocally(employeeUser);
          return notifier;
        }),
        todayTasksProvider.overrideWith((ref) {
          final notifier = TodayTasksNotifier(ref);
          notifier.state = [task];
          return notifier;
        }),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              child: TaskRowItem(
                task: task,
                isDark: false,
              ),
            ),
          ),
        ),
      ),
    );
  }

  group('Employee Task Details Dialog & Interactions Tests', () {
    testWidgets('1. Clicking blank area of task row opens TaskDetailsDialog with canonical fields', (tester) async {
      await tester.pumpWidget(buildEmployeeTestWidget(task: assignedTask));
      await tester.pumpAndSettle();

      // Tap on the blank area of the task row (right side)
      final rowFinder = find.byType(TaskRowItem);
      final rowRight = tester.getTopRight(rowFinder);
      final rowCenter = tester.getCenter(rowFinder);
      await tester.tapAt(Offset(rowRight.dx - 20, rowCenter.dy));
      await tester.pumpAndSettle();

      // Dialog should be open
      expect(find.byType(TaskDetailsDialog), findsOneWidget);
      expect(find.text('Prepare September monthly report'), findsNWidgets(2)); // row + dialog header
      expect(find.text('Prepare September monthly report with client summaries.'), findsOneWidget);
      expect(find.text('Description'), findsOneWidget);
      expect(find.text('Assigned By'), findsOneWidget);
      expect(find.text('Admin'), findsOneWidget);
      expect(find.text('Work Date'), findsOneWidget);
      expect(find.text('Deadline'), findsOneWidget);
      expect(find.text('Due Today • 5:00 PM'), findsOneWidget);
      // Priority and Status are globally removed from TaskDetailsDialog
      expect(find.text('Priority'), findsNothing);
      expect(find.text('Status'), findsNothing);
    });

    testWidgets('2. Employee does NOT see Assigned To, Admin actions, or Review/Approval workflow in dialog', (tester) async {
      await tester.pumpWidget(buildEmployeeTestWidget(task: assignedTask));
      await tester.pumpAndSettle();

      final rowFinder = find.byType(TaskRowItem);
      final rowRight = tester.getTopRight(rowFinder);
      final rowCenter = tester.getCenter(rowFinder);
      await tester.tapAt(Offset(rowRight.dx - 20, rowCenter.dy));
      await tester.pumpAndSettle();

      // Assigned To should NOT appear when viewing own assigned task
      expect(find.text('Assigned To'), findsNothing);

      // Admin-only management actions must NOT appear
      expect(find.text('Edit'), findsNothing);
      expect(find.byTooltip('Delete Task'), findsNothing);
      expect(find.text('Reassign'), findsNothing);

      // Review/approval workflow must NOT appear
      expect(find.text('Submit for Review'), findsNothing);
      expect(find.text('Approval'), findsNothing);
      expect(find.text('Revision'), findsNothing);

      // Direct Mark as Complete button MUST be present
      expect(find.text('Mark as Complete'), findsOneWidget);
    });

    testWidgets('3. Completed task shows Mark as Incomplete for Employee in dialog', (tester) async {
      await tester.pumpWidget(buildEmployeeTestWidget(task: completedTask));
      await tester.pumpAndSettle();

      final rowFinder = find.byType(TaskRowItem);
      final rowRight = tester.getTopRight(rowFinder);
      final rowCenter = tester.getCenter(rowFinder);
      await tester.tapAt(Offset(rowRight.dx - 20, rowCenter.dy));
      await tester.pumpAndSettle();

      expect(find.text('Mark as Incomplete'), findsOneWidget);
    });

    testWidgets('4. Tapping checkbox directly toggles task and does not open details dialog', (tester) async {
      await tester.pumpWidget(buildEmployeeTestWidget(task: assignedTask));
      await tester.pumpAndSettle();

      // Tap on the TaskCheckbox specifically
      await tester.tap(find.byType(TaskCheckbox));
      await tester.pumpAndSettle();

      // Dialog should NOT have opened because the checkbox tap was absorbed
      expect(find.byType(TaskDetailsDialog), findsNothing);
    });

    testWidgets('5. Tapping task title toggles completion and does NOT open details dialog', (tester) async {
      await tester.pumpWidget(buildEmployeeTestWidget(task: assignedTask));
      await tester.pumpAndSettle();

      // Tap on the task title text directly
      await tester.tap(find.text('Prepare September monthly report'));
      await tester.pumpAndSettle();

      // Dialog must NOT open
      expect(find.byType(TaskDetailsDialog), findsNothing);
    });

    testWidgets('6. Employee personal task in TaskDetailsDialog shows Edit, Delete, and Complete/Incomplete', (tester) async {
      final personalTask = TodayTask(
        id: 203,
        title: 'Draft weekly sprint plan',
        description: 'Personal plan for sprint goals',
        priority: 'Medium',
        status: 'Incomplete',
        taskType: 'Personal',
        assignedTo: 'emp02',
        assignedEmployeeName: 'Pooja Verma',
        createdBy: 'emp02',
        taskDate: now,
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(buildEmployeeTestWidget(task: personalTask));
      await tester.pumpAndSettle();

      final rowFinder = find.byType(TaskRowItem);
      final rowRight = tester.getTopRight(rowFinder);
      final rowCenter = tester.getCenter(rowFinder);
      await tester.tapAt(Offset(rowRight.dx - 20, rowCenter.dy));
      await tester.pumpAndSettle();

      // Dialog opens with Edit and Delete
      expect(find.byType(TaskDetailsDialog), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.byTooltip('Delete Task'), findsOneWidget);
      expect(find.text('Mark as Complete'), findsOneWidget);
      expect(find.text('Submit for Review'), findsNothing);
    });

    testWidgets('7. Employee Today Tasks card renders + Add Task button on header and opens Add Task dialog', (tester) async {
      resetAddTodayTaskDialogState();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWith((ref) {
              final notifier = CurrentUserNotifier(ref.watch(authServiceProvider));
              notifier.updateUserLocally(employeeUser);
              return notifier;
            }),
            todayTasksProvider.overrideWith((ref) {
              final notifier = TodayTasksNotifier(ref);
              notifier.state = [assignedTask];
              return notifier;
            }),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 500,
                  height: 400,
                  child: EmployeeTodayTasksWidget(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // + Add Task button exists in header
      expect(find.text('Add Task'), findsOneWidget);

      // Tap + Add Task button
      await tester.tap(find.text('Add Task'));
      await tester.pumpAndSettle();

      // Add Task dialog opens in employee mode (no ASSIGN TO selector)
      expect(find.byType(TaskFormDialog), findsOneWidget);
      expect(find.text('Add Task'), findsNWidgets(2)); // Button + Dialog header
      expect(find.text('ASSIGN TO'), findsNothing);
      expect(find.text('TASK TITLE'), findsOneWidget);
    });

    testWidgets('8. Privacy: Employee sees own personal task with "Personal Task · time" and cannot see Admin or other employees personal tasks', (tester) async {
      final now = DateTime.now();
      final myPersonalTask = TodayTask(
        id: 401,
        title: 'My Own Personal Work',
        taskType: 'Personal',
        assignedTo: 'emp02',
        assignedEmployeeName: 'Pooja Verma',
        createdBy: 'emp02',
        taskDate: now,
        createdAt: DateTime(2026, 9, 18, 11, 15),
        updatedAt: DateTime(2026, 9, 18, 11, 15),
      );
      final adminPersonalTask = TodayTask(
        id: 402,
        title: 'Admin Private Task',
        taskType: 'Personal',
        createdBy: 'admin01',
        taskDate: now,
        createdAt: DateTime(2026, 9, 18, 9, 0),
        updatedAt: DateTime(2026, 9, 18, 9, 0),
      );
      final otherEmployeePersonalTask = TodayTask(
        id: 403,
        title: 'Rahul Private Task',
        taskType: 'Personal',
        assignedTo: 'emp03',
        createdBy: 'emp03',
        assignedEmployeeName: 'Rahul Kumar',
        taskDate: now,
        createdAt: DateTime(2026, 9, 18, 10, 0),
        updatedAt: DateTime(2026, 9, 18, 10, 0),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWith((ref) {
              final notifier = CurrentUserNotifier(ref.watch(authServiceProvider));
              notifier.updateUserLocally(employeeUser);
              return notifier;
            }),
            todayTasksProvider.overrideWith((ref) {
              final notifier = TodayTasksNotifier(ref);
              notifier.state = [myPersonalTask, adminPersonalTask, otherEmployeePersonalTask];
              return notifier;
            }),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 500,
                  height: 400,
                  child: EmployeeTodayTasksWidget(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Employee personal task MUST be shown
      expect(find.text('My Own Personal Work'), findsOneWidget);

      // Metadata MUST show "Personal Task · 11:15 AM"
      expect(find.text('Personal Task \u00B7 11:15 AM'), findsOneWidget);

      // Admin private personal task MUST NOT be shown
      expect(find.text('Admin Private Task'), findsNothing);

      // Other employee private personal task MUST NOT be shown
      expect(find.text('Rahul Private Task'), findsNothing);
    });
  });
}
