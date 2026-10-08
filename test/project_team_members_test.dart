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
  Future<ProjectModel?> loadProjectDetail(String id) async => null;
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

  final sampleEmployees = [
    EmployeeModel(
      id: '1',
      employeeId: 'EMP-1',
      name: 'Rahul Sharma',
      email: 'rahul@example.com',
      phone: '1234567890',
      role: 'Employee',
      department: 'Engineering',
      designation: 'Frontend',
      status: 'Active',
      passwordStatus: 'SET',
      joinDate: now,
      salary: 50000,
    ),
    EmployeeModel(
      id: '2',
      employeeId: 'EMP-2',
      name: 'Priya Singh',
      email: 'priya@example.com',
      phone: '9876543210',
      role: 'Employee',
      department: 'Design',
      designation: 'UI/UX',
      status: 'Active',
      passwordStatus: 'SET',
      joinDate: now,
      salary: 45000,
    ),
  ];

  final projectWithMembers = ProjectModel(
    id: 'PROJ-1',
    projectName: 'Enterprise Portal',
    clientName: 'Acme Corp',
    companyName: 'ApexDesk',
    manager: 'Jane Manager',
    budget: 50000,
    startDate: now,
    deadline: now.add(const Duration(days: 30)),
    description: 'Enterprise Project description',
    status: 'In Progress',
    members: [
      ProjectMemberModel(id: 1, projectId: 1, employeeId: 'EMP-1', employeeName: 'Rahul Sharma', role: 'Developer', createdAt: now),
      ProjectMemberModel(id: 2, projectId: 1, employeeId: 'EMP-2', employeeName: 'Priya Singh', role: 'Designer', createdAt: now),
    ],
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
    description: 'Empty Project description',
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
        employeeProjectsProvider.overrideWithValue([project]),
        projectsProvider.overrideWith((ref) => _FakeProjectsNotifier([project])),
        currentUserProvider.overrideWith((ref) => _FakeCurrentUserNotifier(AsyncValue.data(currentUser))),
        profileProvider.overrideWith((ref) => ProfileNotifier(ProfileData(name: currentUser.name, email: currentUser.email))),
        employeesProvider.overrideWith((ref) => _FakeEmployeesNotifier(sampleEmployees)),
        projectTasksProvider.overrideWith((ref) => _FakeProjectTasksNotifier([])),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 1200,
            height: 900,
            child: EmployeeProjectDetailScreen(projectId: project.id),
          ),
        ),
      ),
    );
  }

  testWidgets('Team Members tab shows compact Project Manager card and member rows with role formatting', (tester) async {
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

    await tester.pumpWidget(createTestWidget(project: projectWithMembers, currentUser: adminUser));
    await tester.pumpAndSettle();

    // Switch to Team Members tab (index 2)
    final teamMembersTab = find.text('Team Members');
    expect(teamMembersTab, findsOneWidget);
    await tester.tap(teamMembersTab);
    await tester.pumpAndSettle();

    // 1. Project Manager Card verification
    expect(find.text('Jane Manager'), findsOneWidget);
    expect(find.text('Project Manager'), findsOneWidget);

    // 2. Assigned Team Members Header
    expect(find.text('Assigned Team Members (2)'), findsOneWidget);

    // 3. Admin sees "+ Add Member" button
    expect(find.widgetWithText(OutlinedButton, 'Add Member'), findsOneWidget);

    // 4. Member rows & role format: "Developer · Frontend" & "Designer · UI/UX"
    expect(find.text('Rahul Sharma'), findsOneWidget);
    expect(find.text('Developer · Frontend'), findsOneWidget);

    expect(find.text('Priya Singh'), findsOneWidget);
    expect(find.text('Designer · UI/UX'), findsOneWidget);
  });

  testWidgets('Team Members tab displays clean empty state when no members exist', (tester) async {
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

    await tester.pumpWidget(createTestWidget(project: emptyProject, currentUser: normalUser));
    await tester.pumpAndSettle();

    // Switch to Team Members tab
    await tester.tap(find.text('Team Members'));
    await tester.pumpAndSettle();

    // 1. Header shows 0 members
    expect(find.text('Assigned Team Members (0)'), findsOneWidget);

    // 2. Empty state texts
    expect(find.text('No team members yet'), findsOneWidget);
    expect(find.text('Add employees to this project'), findsOneWidget);

    // 3. Regular employee without manager privileges should NOT see Add Member button
    expect(find.widgetWithText(OutlinedButton, 'Add Member'), findsNothing);
  });

  testWidgets('Project Manager can see Add Member in empty state', (tester) async {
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

    // Switch to Team Members tab
    await tester.tap(find.text('Team Members'));
    await tester.pumpAndSettle();

    // Project Manager should see "+ Add Member" in empty state
    expect(find.widgetWithText(OutlinedButton, 'Add Member'), findsOneWidget);
  });
}
