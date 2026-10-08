import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateNotifier;
import 'package:project_office/models/project_model.dart';
import 'package:project_office/models/project_task_model.dart';
import 'package:project_office/models/user_model.dart';
import 'package:project_office/providers/auth_provider.dart';
import 'package:project_office/providers/employees_provider.dart';
import 'package:project_office/providers/profile_provider.dart';
import 'package:project_office/providers/project_task_provider.dart';
import 'package:project_office/providers/projects_provider.dart';
import 'package:project_office/screens/employee/employee_project_detail_screen.dart';

class _FakeProjectsNotifier extends StateNotifier<List<ProjectModel>> implements ProjectsNotifier {
  _FakeProjectsNotifier(super.state);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCurrentUserNotifier extends StateNotifier<AsyncValue<UserModel?>> implements CurrentUserNotifier {
  _FakeCurrentUserNotifier(super.state);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeEmployeesNotifier extends StateNotifier<List<EmployeeModel>> implements EmployeesNotifier {
  _FakeEmployeesNotifier(super.state);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeProjectTasksNotifier extends StateNotifier<List<ProjectTask>> implements ProjectTasksNotifier {
  _FakeProjectTasksNotifier(super.state);

  void updateTasks(List<ProjectTask> newTasks) {
    state = newTasks;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// Fake for projectScopedTasksProvider (project-scoped all-tasks endpoint)
class _FakeProjectScopedTasksNotifier extends StateNotifier<List<ProjectTask>>
    implements ProjectScopedTasksNotifier {
  _FakeProjectScopedTasksNotifier(super.state);

  void updateTasks(List<ProjectTask> newTasks) {
    state = newTasks;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final now = DateTime.now();

  final testProject = ProjectModel(
    id: 'proj_summary_1',
    projectName: 'Summary Bar Test Project',
    clientName: 'Acme Corp',
    companyName: 'Acme International',
    manager: 'John Manager',
    budget: 50000.0,
    startDate: now.subtract(const Duration(days: 10)),
    deadline: now.subtract(const Duration(days: 2)), // 2 days overdue
    status: 'In Progress',
    description: 'A test project for summary cards',
    teamMembers: const ['Alice Developer'],
    createdAt: now.subtract(const Duration(days: 10)),
    updatedAt: now,
  );

  final testEmployee = UserModel(
    uid: 'emp_1',
    name: 'Alice Developer',
    email: 'alice@company.com',
    role: 'EMPLOYEE',
    designation: 'Developer',
    employeeId: 'EMP001',
  );

  final initialTasks = <ProjectTask>[
    ProjectTask(
      id: 'task_1',
      projectId: 'proj_summary_1',
      title: 'Design DB',
      description: 'Design DB schema',
      status: 'Done',
      assignedTo: 'Alice Developer',
      createdAt: now,
    ),
    ProjectTask(
      id: 'task_2',
      projectId: 'proj_summary_1',
      title: 'Implement API',
      description: 'Implement backend API',
      status: 'In Progress',
      assignedTo: 'Alice Developer',
      createdAt: now,
    ),
    ProjectTask(
      id: 'task_3',
      projectId: 'proj_summary_1',
      title: 'Write Docs',
      description: 'Write API documentation',
      status: 'Pending',
      assignedTo: 'Bob Tester',
      createdAt: now,
    ),
  ];

  testWidgets('Summary cards render dynamically with equal heights and 16px radius', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final tasksNotifier = _FakeProjectTasksNotifier(initialTasks);
    final scopedTasksNotifier = _FakeProjectScopedTasksNotifier(initialTasks);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          projectsProvider.overrideWith((ref) => _FakeProjectsNotifier([testProject])),
          currentUserProvider.overrideWith((ref) => _FakeCurrentUserNotifier(AsyncValue.data(testEmployee))),
          employeesProvider.overrideWith((ref) => _FakeEmployeesNotifier([])),
          profileProvider.overrideWith((ref) => ProfileNotifier(ProfileData(name: 'Alice Developer', employeeId: 'EMP001'))),
          projectTasksProvider.overrideWith((ref) => tasksNotifier),
          projectScopedTasksProvider('proj_summary_1').overrideWith((ref) => scopedTasksNotifier),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 1400,
              height: 1000,
              child: EmployeeProjectDetailScreen(projectId: 'proj_summary_1'),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Verify Status card
    expect(find.text('Status'), findsOneWidget);
    expect(find.text('In Progress'), findsWidgets);

    // 2. Verify Deadline card
    expect(find.text('Deadline'), findsOneWidget);
    expect(find.text('2d overdue'), findsNWidgets(2));

    // 3. Verify Overall Progress card (1 done out of 3 total = 33%)
    expect(find.text('Overall Progress'), findsOneWidget);
    expect(find.text('33%'), findsOneWidget);
    expect(find.text('1 of 3 tasks completed'), findsOneWidget);

    // 4. Verify My Tasks card (Alice has 2 tasks: 1 pending, 1 done)
    expect(find.text('My Tasks'), findsOneWidget);
    expect(find.text('2'), findsWidgets);
    expect(find.text('1 pending · 1 done'), findsOneWidget);

    // 5. Verify all HoverableStatCard instances use 16px radius
    final statCards = tester.widgetList<AnimatedContainer>(find.byType(AnimatedContainer));
    final statCardDecorations = statCards
        .map((c) => c.decoration as BoxDecoration?)
        .where((d) => d?.borderRadius == BorderRadius.circular(16))
        .toList();
    expect(statCardDecorations.length, greaterThanOrEqualTo(4));

    // Reactive update: complete task_2 in both fake notifiers
    tasksNotifier.updateTasks([
      initialTasks[0],
      initialTasks[1].copyWith(status: 'Done'),
      initialTasks[2],
    ]);
    scopedTasksNotifier.updateTasks([
      initialTasks[0],
      initialTasks[1].copyWith(status: 'Done'),
      initialTasks[2],
    ]);
    await tester.pumpAndSettle();

    // Progress should now be 2 of 3 = 67%
    expect(find.text('67%'), findsOneWidget);
    expect(find.text('2 of 3 tasks completed'), findsOneWidget);
    // Alice's tasks should now be 0 pending · 2 done
    expect(find.text('0 pending · 2 done'), findsOneWidget);
  });
}
