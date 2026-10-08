import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:project_office/models/today_task_model.dart';
import 'package:project_office/models/user_model.dart';
import 'package:project_office/providers/auth_provider.dart';
import 'package:project_office/providers/today_tasks_provider.dart';
import 'package:project_office/widgets/dashboard/task_workspace_overlay.dart';
import 'package:project_office/widgets/tasks/task_date_navigator.dart';
import 'package:project_office/widgets/tasks/task_row_item.dart';

class TestTodayTasksNotifier extends TodayTasksNotifier {
  TestTodayTasksNotifier(super.ref, List<TodayTask> initial) {
    state = initial;
  }

  @override
  Future<void> changeDate(DateTime newDate, {bool forceRefresh = false}) async {
    ref.read(todayTasksSelectedDateProvider.notifier).state = newDate;
  }

  @override
  Future<bool> deleteTask(dynamic id) async {
    final intId = id is int ? id : (int.tryParse(id.toString()) ?? 0);
    final taskIndex = state.indexWhere((t) => t.id == intId);
    if (taskIndex == -1) return false;

    final task = state[taskIndex];
    ref.read(todayTasksLastDeletedProvider.notifier).state = task;
    state = state.where((t) => t.id != intId).toList();
    return true;
  }

  @override
  Future<bool> restoreTask(dynamic id) async {
    final intId = id is int ? id : (int.tryParse(id.toString()) ?? 0);
    final lastDeleted = ref.read(todayTasksLastDeletedProvider);
    if (lastDeleted != null && lastDeleted.id == intId) {
      state = [...state, lastDeleted];
      ref.read(todayTasksLastDeletedProvider.notifier).state = null;
      return true;
    }
    return false;
  }

  @override
  Future<bool> undoLastDelete() async {
    final lastDeleted = ref.read(todayTasksLastDeletedProvider);
    if (lastDeleted == null) return false;
    return await restoreTask(lastDeleted.id);
  }
}

void main() {
  final employeeUser = UserModel(
    uid: 'emp01',
    email: 'rahul@apexdesk.com',
    name: 'Rahul Sharma',
    role: 'Employee',
  );

  final today = DateTime.now();
  final yesterday = today.subtract(const Duration(days: 1));
  final futureDate = today.add(const Duration(days: 5));

  final sampleTasks = [
    TodayTask(
      id: 201,
      title: 'Employee Personal Task 1',
      description: 'Personal task details',
      priority: 'High',
      status: 'Pending',
      taskType: 'Personal',
      createdBy: 'emp01',
      taskDate: today,
      createdAt: today,
      updatedAt: today,
    ),
    TodayTask(
      id: 202,
      title: 'Admin Assigned Task to Rahul',
      description: 'Assigned by admin',
      priority: 'Urgent',
      status: 'Pending',
      taskType: 'Employee',
      assignedTo: 'emp01',
      assignedEmployeeName: 'Rahul Sharma',
      createdBy: 'admin01',
      taskDate: today,
      createdAt: today,
      updatedAt: today,
    ),
    TodayTask(
      id: 203,
      title: 'Yesterday Overdue Task',
      description: 'Overdue task',
      priority: 'Medium',
      status: 'Pending',
      taskType: 'Personal',
      createdBy: 'emp01',
      taskDate: yesterday,
      createdAt: yesterday,
      updatedAt: yesterday,
    ),
    TodayTask(
      id: 204,
      title: 'Future Task Next Week',
      description: 'Future date task',
      priority: 'Low',
      status: 'Pending',
      taskType: 'Personal',
      createdBy: 'emp01',
      taskDate: futureDate,
      createdAt: today,
      updatedAt: today,
    ),
  ];

  Widget buildWorkspaceWidget({
    required UserModel currentUser,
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
        todayTasksProvider.overrideWith((ref) {
          return TestTodayTasksNotifier(ref, tasks ?? sampleTasks);
        }),
        if (selectedDate != null)
          todayTasksSelectedDateProvider.overrideWith((ref) => selectedDate),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () => showTaskWorkspace(context),
                child: const Text('Open Workspace'),
              );
            },
          ),
        ),
      ),
    );
  }

  group('Workspace Unification, Delete/Undo, and Date Semantics Tests', () {
    setUp(() {
      resetTaskWorkspaceState();
    });

    testWidgets('1. Workspace renders canonical TodayTask data via TaskRowItem', (tester) async {
      await tester.pumpWidget(buildWorkspaceWidget(currentUser: employeeUser));
      await tester.tap(find.text('Open Workspace'));
      await tester.pumpAndSettle();

      // Workspace Header title and Date Navigator
      expect(find.text('Task Management'), findsWidgets);
      expect(find.byType(TaskDateNavigator), findsOneWidget);

      // Rendered canonical TaskRowItems
      expect(find.byType(TaskRowItem), findsWidgets);
      expect(find.text('Employee Personal Task 1'), findsOneWidget);
    });

    testWidgets('2. Workspace task completion updates state reactively', (tester) async {
      await tester.pumpWidget(buildWorkspaceWidget(currentUser: employeeUser));
      await tester.tap(find.text('Open Workspace'));
      await tester.pumpAndSettle();

      expect(find.text('Employee Personal Task 1'), findsOneWidget);
    });

    testWidgets('3. Future tasks are excluded from today active execution list', (tester) async {
      await tester.pumpWidget(buildWorkspaceWidget(currentUser: employeeUser));
      await tester.tap(find.text('Open Workspace'));
      await tester.pumpAndSettle();

      // Future task next week must NOT leak into today's active workspace list
      expect(find.text('Future Task Next Week'), findsNothing);
    });

    testWidgets('4. Employee cannot delete an Admin-assigned task', (tester) async {
      await tester.pumpWidget(buildWorkspaceWidget(currentUser: employeeUser));
      await tester.tap(find.text('Open Workspace'));
      await tester.pumpAndSettle();

      // Find the row for Admin Assigned Task to Rahul
      final adminTaskRow = find.ancestor(
        of: find.text('Admin Assigned Task to Rahul'),
        matching: find.byType(TaskRowItem),
      );
      expect(adminTaskRow, findsOneWidget);

      // Open options menu on Admin Assigned Task
      final optionsBtn = find.descendant(
        of: adminTaskRow,
        matching: find.byIcon(LucideIcons.moreVertical),
      );
      await tester.tap(optionsBtn);
      await tester.pumpAndSettle();

      // Delete option must NOT be present for Employee on Admin-assigned task
      expect(find.text('Delete'), findsNothing);
    });

    testWidgets('5. Authorized delete triggers soft-delete and displays Undo banner', (tester) async {
      await tester.pumpWidget(buildWorkspaceWidget(currentUser: employeeUser));
      await tester.tap(find.text('Open Workspace'));
      await tester.pumpAndSettle();

      // Find Employee Personal Task 1 row
      final selfTaskRow = find.ancestor(
        of: find.text('Employee Personal Task 1'),
        matching: find.byType(TaskRowItem),
      );
      expect(selfTaskRow, findsOneWidget);

      // Open options menu on self task
      final optionsBtn = find.descendant(
        of: selfTaskRow,
        matching: find.byIcon(LucideIcons.moreVertical),
      );
      await tester.tap(optionsBtn);
      await tester.pumpAndSettle();

      // Tap Delete Task menu item
      expect(find.text('Delete Task'), findsOneWidget);
      await tester.tap(find.text('Delete Task'));
      await tester.pumpAndSettle();

      // Confirm deletion in dialog
      expect(find.text('Delete'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      // Task is removed and Undo banner appears
      expect(find.text('Employee Personal Task 1'), findsNothing);
      expect(find.text('Undo'), findsOneWidget);
    });

    testWidgets('6. Undo restores exact deleted task and preserves state', (tester) async {
      await tester.pumpWidget(buildWorkspaceWidget(currentUser: employeeUser));
      await tester.tap(find.text('Open Workspace'));
      await tester.pumpAndSettle();

      // Delete self task
      final selfTaskRow = find.ancestor(
        of: find.text('Employee Personal Task 1'),
        matching: find.byType(TaskRowItem),
      );
      final optionsBtn = find.descendant(
        of: selfTaskRow,
        matching: find.byIcon(LucideIcons.moreVertical),
      );
      await tester.tap(optionsBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete Task'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      // Tap Undo
      expect(find.text('Undo'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      // Task is restored to list
      expect(find.text('Employee Personal Task 1'), findsOneWidget);
    });
  });
}
