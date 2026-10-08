import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:project_office/models/today_task_model.dart';
import 'package:project_office/models/user_model.dart';
import 'package:project_office/providers/auth_provider.dart';
import 'package:project_office/providers/employees_provider.dart';
import 'package:project_office/services/employee_service.dart';
import 'package:project_office/providers/today_tasks_provider.dart';
import 'package:project_office/providers/impersonation_provider.dart';
import 'package:project_office/widgets/dashboard/dialogs/add_today_task_dialog.dart';

class MockEmployeesNotifier extends EmployeesNotifier {
  MockEmployeesNotifier(List<EmployeeModel> initial) : super(EmployeeService()) {
    state = initial;
  }
}

void main() {
  final employeeUser = UserModel(
    uid: 'emp01',
    email: 'rahul@apexdesk.com',
    name: 'Rahul Sharma',
    role: 'Employee',
  );

  final adminUser = UserModel(
    uid: 'admin01',
    email: 'admin@apexdesk.com',
    name: 'Chief Admin',
    role: 'Admin',
  );

  final mockEmployees = [
    EmployeeModel(
      id: '1',
      employeeId: 'EMP-001',
      name: 'Aman Singhaniya',
      email: 'aman@apexdesk.com',
      phone: '9876543210',
      role: 'Employee',
      designation: 'Senior Flutter Dev',
      department: 'Mobile Tech',
      status: 'Active',
      passwordStatus: 'SET',
      joinDate: DateTime(2025, 1, 1),
      salary: 85000,
    ),
    EmployeeModel(
      id: '2',
      employeeId: 'EMP-002',
      name: 'Pooja Verma',
      email: 'pooja@apexdesk.com',
      phone: '9876543211',
      role: 'Employee',
      designation: 'Backend Architect',
      department: 'Core Infra',
      status: 'Active',
      passwordStatus: 'SET',
      joinDate: DateTime(2025, 2, 1),
      salary: 95000,
    ),
  ];

  Widget buildTestWidget({
    required UserModel currentUser,
    TodayTask? editTask,
    DateTime? selectedDashboardDate,
  }) {
    return ProviderScope(
      overrides: [
        currentUserProvider.overrideWith((ref) {
          final notifier = CurrentUserNotifier(ref.watch(authServiceProvider));
          notifier.updateUserLocally(currentUser);
          return notifier;
        }),
        employeesProvider.overrideWith((ref) => MockEmployeesNotifier(mockEmployees)),
        if (selectedDashboardDate != null)
          todayTasksSelectedDateProvider.overrideWith((ref) => selectedDashboardDate),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () => showAddTodayTaskDialog(context, editTask: editTask),
                child: const Text('Open Dialog'),
              );
            },
          ),
        ),
      ),
    );
  }

  group('Phase 5B: Role-Aware Add Task Modal UX Tests', () {
    setUp(() {
      resetAddTodayTaskDialogState();
    });

    testWidgets('1. Employee mode: Zero assignment UI, no Personal/Employee segmented control', (tester) async {
      await tester.pumpWidget(buildTestWidget(currentUser: employeeUser));
      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Verify Header
      expect(find.text('Add Task'), findsOneWidget);
      expect(find.text('Plan your work for this day'), findsOneWidget);

      // Verify NO Personal / Employee toggle or tabs
      expect(find.text('Personal'), findsNothing);
      expect(find.text('Employee'), findsNothing);
      expect(find.text('Task Type'), findsNothing);

      // Verify NO Assign To selector
      expect(find.text('ASSIGN TO'), findsNothing);
      expect(find.text('Myself'), findsNothing);
      expect(find.text('Select Employee…'), findsNothing);

      // Verify standard fields are present
      expect(find.text('TASK TITLE'), findsOneWidget);
      expect(find.text('DESCRIPTION'), findsOneWidget);
      expect(find.text('WORK DATE'), findsOneWidget);
      expect(find.text('PRIORITY'), findsNothing);
      expect(find.text('DEADLINE'), findsOneWidget);

      // Create mode must NOT display Status
      expect(find.text('STATUS'), findsNothing);
      expect(find.text('Create Task'), findsOneWidget);
    });

    testWidgets('2. Admin mode: Assign To selector appears with Myself as default', (tester) async {
      await tester.pumpWidget(buildTestWidget(currentUser: adminUser));
      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Verify Assign To exists for Admin
      expect(find.text('ASSIGN TO'), findsOneWidget);
      expect(find.text('Myself'), findsOneWidget);

      // Verify NO legacy segmented control
      expect(find.text('Task Type'), findsNothing);

      // Tap Assign To dropdown to verify options
      await tester.tap(find.text('Myself'));
      await tester.pumpAndSettle();

      // Active employees should appear in the menu
      expect(find.text('Aman Singhaniya'), findsOneWidget);
      expect(find.text('Pooja Verma'), findsOneWidget);

      // Select Aman Singhaniya
      await tester.tap(find.text('Aman Singhaniya'));
      await tester.pumpAndSettle();

      // Selector should now display Aman Singhaniya
      expect(find.text('Aman Singhaniya'), findsOneWidget);
    });

    testWidgets('3. Empty title triggers required field validation', (tester) async {
      await tester.pumpWidget(buildTestWidget(currentUser: employeeUser));
      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Tap Create Task without entering a title
      await tester.tap(find.text('Create Task'));
      await tester.pumpAndSettle();

      // Verify validation message
      expect(find.text('Task title is required'), findsOneWidget);
    });

    testWidgets('4. Selected dashboard date propagates to default Work Date', (tester) async {
      final customDate = DateTime(2026, 10, 15);
      await tester.pumpWidget(
        buildTestWidget(
          currentUser: employeeUser,
          selectedDashboardDate: customDate,
        ),
      );
      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Verify the formatted date reflects Oct 15, 2026
      expect(find.text('Oct 15, 2026'), findsOneWidget);
    });

    testWidgets('5. Edit mode vs Create mode: Status and labels adapt properly', (tester) async {
      final existingTask = TodayTask(
        id: 77,
        title: 'Review PR #45',
        description: 'Check architecture guidelines',
        priority: 'High',
        status: 'In Progress',
        taskType: 'Personal',
        createdAt: DateTime(2026, 9, 10),
        updatedAt: DateTime(2026, 9, 10),
      );

      // In Employee Edit Mode
      await tester.pumpWidget(
        buildTestWidget(currentUser: employeeUser, editTask: existingTask),
      );
      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Header should say Edit Task
      expect(find.text('Edit Task'), findsOneWidget);
      expect(find.text('Update your task details'), findsNothing); // Subtitle check
      expect(find.text('Update task details and tracking'), findsOneWidget);

      // Primary button should say Update Task
      expect(find.text('Update Task'), findsOneWidget);
      expect(find.text('Create Task'), findsNothing);

      // STATUS field must NOT appear in Edit Mode under Global UI Removal Rule
      expect(find.text('STATUS'), findsNothing);

      // Title should be pre-filled
      expect(find.text('Review PR #45'), findsOneWidget);

      // Employee still must NOT see Assign To
      expect(find.text('ASSIGN TO'), findsNothing);
    });

    testWidgets('6. Duplicate submission prevention: _isSaving prevents re-entrancy and disables submit button', (tester) async {
      await tester.pumpWidget(buildTestWidget(currentUser: employeeUser));
      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Find title field and enter text
      final titleField = find.byType(TextFormField).first;
      await tester.enterText(titleField, 'Task for duplicate submit test');
      await tester.pumpAndSettle();

      // Tap Create Task button once
      final createBtnFinder = find.widgetWithText(FilledButton, 'Create Task');
      expect(createBtnFinder, findsOneWidget);

      // Verify initial button is enabled (onPressed is non-null)
      final btnBefore = tester.widget<FilledButton>(createBtnFinder);
      expect(btnBefore.onPressed, isNotNull);

      // Tap the button
      await tester.tap(createBtnFinder);
      await tester.pump(); // Start async operation

      // Verify that while saving is in progress, progress indicator appears and submit button is disabled
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      final filledButtonDuringSave = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(filledButtonDuringSave.onPressed, isNull);

      // Finish test frame
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('7. Employee cannot assign another employee (zero assignment controls)', (tester) async {
      await tester.pumpWidget(buildTestWidget(currentUser: employeeUser));
      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Thoroughly verify complete absence of assignment fields
      expect(find.text('ASSIGN TO'), findsNothing);
      expect(find.text('Assign to'), findsNothing);
      expect(find.text('Employee'), findsNothing);
      expect(find.text('Personal'), findsNothing);
      expect(find.text('Task Type'), findsNothing);
      expect(find.text('Select Employee…'), findsNothing);
    });

    testWidgets('8. Admin-assigned task ownership cannot be changed by employee', (tester) async {
      final adminAssignedTask = TodayTask(
        id: 99,
        title: 'Security Audit Implementation',
        description: 'Assigned by admin to employee',
        priority: 'Urgent',
        status: 'Pending',
        taskType: 'Employee',
        assignedTo: 'emp01',
        assignedEmployeeName: 'Rahul Sharma',
        createdBy: 'admin01',
        createdAt: DateTime(2026, 9, 10),
        updatedAt: DateTime(2026, 9, 10),
      );

      // Employee opens the admin-assigned task
      await tester.pumpWidget(
        buildTestWidget(currentUser: employeeUser, editTask: adminAssignedTask),
      );
      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Verify edit dialog opens
      expect(find.text('Edit Task'), findsOneWidget);

      // Verify that the Employee CANNOT see or modify assignment
      expect(find.text('ASSIGN TO'), findsNothing);
      expect(find.text('Myself'), findsNothing);
      expect(find.text('Aman Singhaniya'), findsNothing);
    });

    testWidgets('9. Impersonation mode: When Admin impersonates an employee, assignment UI is hidden and employee rules apply', (tester) async {
      resetAddTodayTaskDialogState();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWith((ref) {
              final notifier = CurrentUserNotifier(ref.watch(authServiceProvider));
              notifier.updateUserLocally(adminUser); // Logged in as Admin
              return notifier;
            }),
            impersonationProvider.overrideWith((ref) {
              final notifier = ImpersonationNotifier(ref);
              notifier.state = const ImpersonationState(
                isImpersonating: true,
                impersonatedEmployeeId: 'emp01',
                impersonatedEmployeeName: 'Rahul Sharma',
              );
              return notifier;
            }),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => showAddTodayTaskDialog(context),
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Impersonation mode must enforce employee rules (no ASSIGN TO selector)
      expect(find.text('Add Task'), findsOneWidget);
      expect(find.text('ASSIGN TO'), findsNothing);
      expect(find.text('TASK TITLE'), findsOneWidget);
    });
  });
}
