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
  Future<ProjectModel> updateProject(String id, Map<String, dynamic> data) async {
    final idx = state.indexWhere((p) => p.id == id);
    if (idx != -1) {
      final updated = state[idx].copyWith(
        description: data['description'] as String?,
      );
      state = [
        ...state.sublist(0, idx),
        updated,
        ...state.sublist(idx + 1),
      ];
      return updated;
    }
    throw Exception('Project not found');
  }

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
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final now = DateTime.now();

  final projectWithDescription = ProjectModel(
    id: 'PROJ-1',
    projectName: 'Enterprise Portal',
    clientName: 'Acme Corp',
    companyName: 'ApexDesk',
    manager: 'Jane Manager',
    budget: 50000,
    startDate: now,
    deadline: now.add(const Duration(days: 30)),
    description: 'Build an employee management system for managing employees, tasks and project activities.',
    status: 'In Progress',
    members: const [],
    createdAt: now,
  );

  final emptyProject = ProjectModel(
    id: 'PROJ-EMPTY',
    projectName: 'Empty Project',
    clientName: 'Acme Corp',
    companyName: 'ApexDesk',
    manager: 'Jane Manager',
    budget: 50000,
    startDate: now,
    deadline: now.add(const Duration(days: 30)),
    description: '',
    status: 'In Progress',
    members: const [],
    teamMembers: const [],
    createdAt: now,
  );

  Widget createTestWidget({
    required ProjectModel project,
    required UserModel currentUser,
  }) {
    return ProviderScope(
      overrides: [
        projectsProvider.overrideWith((ref) => _FakeProjectsNotifier([project])),
        currentUserProvider.overrideWith((ref) => _FakeCurrentUserNotifier(AsyncValue.data(currentUser))),
        profileProvider.overrideWith((ref) => ProfileNotifier(ProfileData(name: currentUser.name, email: currentUser.email))),
        employeesProvider.overrideWith((ref) => _FakeEmployeesNotifier([])),
        projectTasksProvider.overrideWith((ref) => _FakeProjectTasksNotifier([])),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 1400,
            height: 1000,
            child: EmployeeProjectDetailScreen(projectId: project.id),
          ),
        ),
      ),
    );
  }

  testWidgets('Project Overview shows "Project Description & Goals" with clean text and edit icon for Admin', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final adminUser = UserModel(
      uid: 'ADM-1',
      name: 'Admin User',
      email: 'admin@apexdesk.com',
      phone: '111',
      role: 'admin',
      department: 'Management',
      designation: 'Administrator',
      joiningDate: now.toIso8601String(),
    );

    await tester.pumpWidget(createTestWidget(project: projectWithDescription, currentUser: adminUser));
    await tester.pumpAndSettle();

    // 1. Title verification
    expect(find.text('Project Description & Goals'), findsOneWidget);

    // 2. Sub-heading and clean body text verification
    expect(find.text('Project Description'), findsOneWidget);
    expect(
      find.text('Build an employee management system for managing employees, tasks and project activities.'),
      findsOneWidget,
    );

    // 3. Edit icon is visible for Admin
    expect(find.byTooltip('Edit Description'), findsOneWidget);
  });

  testWidgets('Non-manager employee does not see edit icon in Description & Goals card', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final normalUser = UserModel(
      uid: 'EMP-99',
      name: 'Bob Employee',
      email: 'bob@apexdesk.com',
      phone: '222',
      role: 'employee',
      department: 'Engineering',
      designation: 'Developer',
      joiningDate: now.toIso8601String(),
    );

    final projectWithBob = projectWithDescription.copyWith(
      teamMembers: ['Bob Employee'],
    );

    await tester.pumpWidget(createTestWidget(project: projectWithBob, currentUser: normalUser));
    await tester.pumpAndSettle();

    expect(find.text('Project Description & Goals'), findsOneWidget);
    expect(find.byTooltip('Edit Description'), findsNothing);
  });

  testWidgets('Empty description displays clean empty state with subtle Add description action', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final managerUser = UserModel(
      uid: 'MGR-1',
      name: 'Jane Manager',
      email: 'jane@apexdesk.com',
      phone: '333',
      role: 'employee',
      department: 'Management',
      designation: 'Lead',
      joiningDate: now.toIso8601String(),
    );

    await tester.pumpWidget(createTestWidget(project: emptyProject, currentUser: managerUser));
    await tester.pumpAndSettle();

    // Empty state text
    expect(find.text('No project description added yet.'), findsOneWidget);
    expect(find.text('Add description'), findsOneWidget);
  });

  testWidgets('Clicking edit icon opens Edit Project dialog, and saving updates description immediately', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final managerUser = UserModel(
      uid: 'MGR-1',
      name: 'Jane Manager',
      email: 'jane@apexdesk.com',
      phone: '333',
      role: 'employee',
      department: 'Management',
      designation: 'Lead',
      joiningDate: now.toIso8601String(),
    );

    await tester.pumpWidget(createTestWidget(project: projectWithDescription, currentUser: managerUser));
    await tester.pumpAndSettle();

    // Tap edit icon
    await tester.tap(find.byTooltip('Edit Description'));
    await tester.pumpAndSettle();

    // Verify dialog opened
    expect(find.text('Edit Project'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Save Changes'), findsOneWidget);

    // Enter new description
    final textField = find.byType(TextFormField);
    expect(textField, findsOneWidget);
    await tester.enterText(textField, 'Updated project scope and deliverables for Q4.');
    await tester.pumpAndSettle();

    // Tap Save Changes
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    // Verify dialog closed and Overview card shows new text
    expect(find.text('Edit Project'), findsNothing);
    expect(find.text('Updated project scope and deliverables for Q4.'), findsOneWidget);
  });
}
