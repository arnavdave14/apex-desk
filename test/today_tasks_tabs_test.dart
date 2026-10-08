import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:project_office/models/today_task_model.dart';
import 'package:project_office/models/user_model.dart';
import 'package:project_office/providers/auth_provider.dart';
import 'package:project_office/providers/impersonation_provider.dart';
import 'package:project_office/providers/today_tasks_provider.dart';
import 'package:project_office/widgets/dashboard/today_tasks_section.dart';
import 'package:project_office/widgets/employee/employee_today_tasks_widget.dart';

void main() {
  final adminUser = UserModel(
    uid: 'admin01',
    employeeId: 'admin01',
    email: 'admin@apexdesk.com',
    name: 'Admin User',
    role: 'Admin',
  );

  final employeeUser = UserModel(
    uid: 'emp02',
    employeeId: 'emp02',
    email: 'pooja@apexdesk.com',
    name: 'Pooja Verma',
    role: 'Employee',
  );

  final today = DateTime.now();
  final yesterday = today.subtract(const Duration(days: 1));

  final sampleTasks = [
    // Admin Personal Task
    TodayTask(
      id: 1,
      title: 'Admin Personal Task A',
      taskType: 'Personal',
      status: 'Completed',
      createdBy: 'admin01',
      taskDate: today,
      createdAt: today,
      updatedAt: today,
    ),
    // Admin Personal Task Pending
    TodayTask(
      id: 2,
      title: 'Admin Personal Task B',
      taskType: 'Personal',
      status: 'Pending',
      createdBy: 'admin01',
      taskDate: today,
      createdAt: today,
      updatedAt: today,
    ),
    // Assigned to Employee (Pooja) by Admin
    TodayTask(
      id: 3,
      title: 'Delegated Task to Pooja Completed',
      taskType: 'Employee',
      assignedTo: 'emp02',
      assignedEmployeeName: 'Pooja Verma',
      createdBy: 'admin01',
      status: 'Completed',
      assignedAt: today,
      taskDate: today,
      createdAt: today,
      updatedAt: today,
    ),
    TodayTask(
      id: 4,
      title: 'Delegated Task to Pooja Pending',
      taskType: 'Employee',
      assignedTo: 'emp02',
      assignedEmployeeName: 'Pooja Verma',
      createdBy: 'admin01',
      status: 'Pending',
      assignedAt: today,
      taskDate: today,
      createdAt: today,
      updatedAt: today,
    ),
    // Employee Pooja's Personal Task
    TodayTask(
      id: 5,
      title: 'Pooja Personal Secret Task',
      taskType: 'Personal',
      assignedTo: 'emp02',
      createdBy: 'emp02',
      assignedEmployeeName: 'Pooja Verma',
      status: 'Pending',
      taskDate: today,
      createdAt: today,
      updatedAt: today,
    ),
  ];

  Widget buildScope({
    required Widget child,
    required UserModel currentUser,
    ImpersonationState? impersonation,
    List<TodayTask>? tasks,
    DateTime? selectedDate,
  }) {
    return ProviderScope(
      overrides: [
        currentUserProvider.overrideWith((ref) {
          final notifier = CurrentUserNotifier(ref.watch(authServiceProvider));
          notifier.updateUserLocally(currentUser);
          return notifier;
        }),
        if (impersonation != null)
          impersonationProvider.overrideWith((ref) {
            final notifier = ImpersonationNotifier(ref);
            notifier.state = impersonation;
            return notifier;
          }),
        todayTasksProvider.overrideWith((ref) {
          final notifier = TodayTasksNotifier(ref);
          notifier.state = tasks ?? sampleTasks;
          return notifier;
        }),
        todayTasksSelectedDateProvider.overrideWith((ref) => selectedDate ?? today),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 500,
            height: 400,
            child: child,
          ),
        ),
      ),
    );
  }

  group('Today\'s Tasks Card Tabs & Segregation Tests', () {
    testWidgets('1. Admin View: Personal Tasks tab shows only Admin personal tasks and calculates progress', (tester) async {
      await tester.pumpWidget(buildScope(
        child: const TodayTasksSection(),
        currentUser: adminUser,
      ));
      await tester.pumpAndSettle();

      // Active tab default is Personal Tasks
      expect(find.text('Personal Tasks'), findsOneWidget);
      expect(find.text('Assigned Tasks'), findsOneWidget);

      // Admin's 2 personal tasks are visible (1 completed, 1 pending = 1 of 2 completed -> 50%)
      expect(find.text('Admin Personal Task A'), findsOneWidget);
      expect(find.text('Admin Personal Task B'), findsOneWidget);

      // Assigned tasks and employee personal tasks NOT visible
      expect(find.text('Delegated Task to Pooja Completed'), findsNothing);
      expect(find.text('Delegated Task to Pooja Pending'), findsNothing);
      expect(find.text('Pooja Personal Secret Task'), findsNothing);

      // Progress for Personal tab: 1 of 2 completed (50%)
      expect(find.text('1 of 2 completed'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
    });

    testWidgets('2. Admin View: Assigned Tasks tab shows only tasks assigned by Admin to employees', (tester) async {
      await tester.pumpWidget(buildScope(
        child: const TodayTasksSection(),
        currentUser: adminUser,
      ));
      await tester.pumpAndSettle();

      // Switch to Assigned Tasks tab
      await tester.tap(find.text('Assigned Tasks'));
      await tester.pumpAndSettle();

      // Delegated tasks to employees are visible (1 completed, 1 pending = 1 of 2 completed -> 50%)
      expect(find.text('Delegated Task to Pooja Completed'), findsOneWidget);
      expect(find.text('Delegated Task to Pooja Pending'), findsOneWidget);

      // Admin's personal tasks and employee personal tasks NOT visible
      expect(find.text('Admin Personal Task A'), findsNothing);
      expect(find.text('Admin Personal Task B'), findsNothing);
      expect(find.text('Pooja Personal Secret Task'), findsNothing);

      // Progress for Assigned tab: 1 of 2 completed (50%)
      expect(find.text('1 of 2 completed'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
    });

    testWidgets('3. Employee View: Personal Tasks tab shows only Employee\'s personal tasks', (tester) async {
      await tester.pumpWidget(buildScope(
        child: const EmployeeTodayTasksWidget(),
        currentUser: employeeUser,
      ));
      await tester.pumpAndSettle();

      // Personal Tasks default tab: only Pooja's personal task visible
      expect(find.text('Pooja Personal Secret Task'), findsOneWidget);

      // Admin personal tasks and assigned tasks NOT visible
      expect(find.text('Admin Personal Task A'), findsNothing);
      expect(find.text('Admin Personal Task B'), findsNothing);
      expect(find.text('Delegated Task to Pooja Completed'), findsNothing);
      expect(find.text('Delegated Task to Pooja Pending'), findsNothing);

      // Progress: 0 of 1 completed -> 0%
      expect(find.text('0 of 1 completed'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
    });

    testWidgets('4. Employee View: Assigned Tasks tab shows only tasks assigned to Employee', (tester) async {
      await tester.pumpWidget(buildScope(
        child: const EmployeeTodayTasksWidget(),
        currentUser: employeeUser,
      ));
      await tester.pumpAndSettle();

      // Switch to Assigned Tasks tab
      await tester.tap(find.text('Assigned Tasks'));
      await tester.pumpAndSettle();

      // Delegated tasks assigned to Pooja are visible
      expect(find.text('Delegated Task to Pooja Completed'), findsOneWidget);
      expect(find.text('Delegated Task to Pooja Pending'), findsOneWidget);

      // Personal tasks NOT visible
      expect(find.text('Pooja Personal Secret Task'), findsNothing);
      expect(find.text('Admin Personal Task A'), findsNothing);

      // Progress: 1 of 2 completed -> 50%
      expect(find.text('1 of 2 completed'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
    });

    testWidgets('5. Admin -> Employee View (Impersonation): respects viewed employee scope and hides Admin personal tasks', (tester) async {
      final impersonation = ImpersonationState(
        isImpersonating: true,
        impersonatedEmployeeId: 'emp02',
        impersonatedEmployeeName: 'Pooja Verma',
      );

      await tester.pumpWidget(buildScope(
        child: const EmployeeTodayTasksWidget(),
        currentUser: adminUser,
        impersonation: impersonation,
      ));
      await tester.pumpAndSettle();

      // In Personal Tasks tab: Shows viewed employee's personal tasks
      expect(find.text('Pooja Personal Secret Task'), findsOneWidget);

      // CRITICAL PRIVACY: Admin's personal tasks MUST NEVER BE EXPOSED!
      expect(find.text('Admin Personal Task A'), findsNothing);
      expect(find.text('Admin Personal Task B'), findsNothing);

      // Assigned tasks NOT shown in Personal tab
      expect(find.text('Delegated Task to Pooja Completed'), findsNothing);

      // Switch to Assigned Tasks tab
      await tester.tap(find.text('Assigned Tasks'));
      await tester.pumpAndSettle();

      // Shows tasks assigned to viewed employee
      expect(find.text('Delegated Task to Pooja Completed'), findsOneWidget);
      expect(find.text('Delegated Task to Pooja Pending'), findsOneWidget);

      // Admin's personal tasks MUST NEVER BE EXPOSED on Assigned tab either!
      expect(find.text('Admin Personal Task A'), findsNothing);
      expect(find.text('Admin Personal Task B'), findsNothing);
      expect(find.text('Pooja Personal Secret Task'), findsNothing);
    });

    testWidgets('6. Switching tabs does not leak or mix tasks', (tester) async {
      await tester.pumpWidget(buildScope(
        child: const TodayTasksSection(),
        currentUser: adminUser,
      ));
      await tester.pumpAndSettle();

      // Cycle Personal -> Assigned -> Personal
      expect(find.text('Admin Personal Task A'), findsOneWidget);
      expect(find.text('Delegated Task to Pooja Completed'), findsNothing);

      await tester.tap(find.text('Assigned Tasks'));
      await tester.pumpAndSettle();

      expect(find.text('Delegated Task to Pooja Completed'), findsOneWidget);
      expect(find.text('Admin Personal Task A'), findsNothing);

      await tester.tap(find.text('Personal Tasks'));
      await tester.pumpAndSettle();

      expect(find.text('Admin Personal Task A'), findsOneWidget);
      expect(find.text('Delegated Task to Pooja Completed'), findsNothing);
    });

    testWidgets('7. Date navigation works with both Personal and Assigned tabs', (tester) async {
      final multiDate = [
        TodayTask(
          id: 10,
          title: 'Yesterday Admin Personal',
          taskType: 'Personal',
          createdBy: 'admin01',
          taskDate: yesterday,
          createdAt: yesterday,
          updatedAt: yesterday,
        ),
        TodayTask(
          id: 11,
          title: 'Yesterday Delegated to Pooja',
          taskType: 'Employee',
          assignedTo: 'emp02',
          createdBy: 'admin01',
          assignedAt: yesterday,
          taskDate: yesterday,
          createdAt: yesterday,
          updatedAt: yesterday,
        ),
      ];

      await tester.pumpWidget(buildScope(
        child: const TodayTasksSection(),
        currentUser: adminUser,
        tasks: multiDate,
        selectedDate: yesterday,
      ));
      await tester.pumpAndSettle();

      // Personal tab for yesterday
      expect(find.text('Yesterday Admin Personal'), findsOneWidget);
      expect(find.text('Yesterday Delegated to Pooja'), findsNothing);

      // Assigned tab for yesterday
      await tester.tap(find.text('Assigned Tasks'));
      await tester.pumpAndSettle();

      expect(find.text('Yesterday Delegated to Pooja'), findsOneWidget);
      expect(find.text('Yesterday Admin Personal'), findsNothing);
    });

    testWidgets('8. Add Task button is present and clickable in both Admin and Employee card', (tester) async {
      // In Admin card
      await tester.pumpWidget(buildScope(
        child: const TodayTasksSection(),
        currentUser: adminUser,
      ));
      await tester.pumpAndSettle();
      expect(find.text('Add Task'), findsOneWidget);

      // In Employee card
      await tester.pumpWidget(buildScope(
        child: const EmployeeTodayTasksWidget(),
        currentUser: employeeUser,
      ));
      await tester.pumpAndSettle();
      expect(find.text('Add Task'), findsOneWidget);
    });
  });
}
