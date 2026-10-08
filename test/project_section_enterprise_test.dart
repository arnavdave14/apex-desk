import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateNotifier;
import 'package:project_office/models/project_model.dart';
import 'package:project_office/models/project_status.dart';
import 'package:project_office/models/project_task_model.dart';
import 'package:project_office/models/user_model.dart';
import 'package:project_office/providers/projects_provider.dart';
import 'package:project_office/providers/project_task_provider.dart';
import 'package:project_office/providers/auth_provider.dart';
import 'package:project_office/widgets/project/project_kanban_board.dart';

class FakeProjectsNotifier extends StateNotifier<List<ProjectModel>> implements ProjectsNotifier {
  FakeProjectsNotifier(super.state);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeCurrentUserNotifier extends StateNotifier<AsyncValue<UserModel?>> implements CurrentUserNotifier {
  FakeCurrentUserNotifier(super.state);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeProjectTasksNotifier extends StateNotifier<List<ProjectTask>> implements ProjectTasksNotifier {
  FakeProjectTasksNotifier(super.state);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('1. Status Mapping & Normalization Tests', () {
    test('Canonical status maps legacy and current status strings properly', () {
      expect(ProjectStatus.fromString('Pending'), ProjectStatus.pending);
      expect(ProjectStatus.fromString('pending'), ProjectStatus.pending);

      expect(ProjectStatus.fromString('Running'), ProjectStatus.inProgress);
      expect(ProjectStatus.fromString('In Progress'), ProjectStatus.inProgress);
      expect(ProjectStatus.fromString('in_progress'), ProjectStatus.inProgress);

      expect(ProjectStatus.fromString('Review'), ProjectStatus.review);
      expect(ProjectStatus.fromString('review'), ProjectStatus.review);

      expect(ProjectStatus.fromString('Done'), ProjectStatus.completed);
      expect(ProjectStatus.fromString('Completed'), ProjectStatus.completed);
      expect(ProjectStatus.fromString('completed'), ProjectStatus.completed);

      expect(ProjectStatus.fromString('Archived'), ProjectStatus.archived);
      expect(ProjectStatus.fromString('unknown_status'), ProjectStatus.pending);
    });

    test('ProjectModel canonicalStatus getter returns normalized enum', () {
      final now = DateTime.now();
      final p1 = ProjectModel(
        id: '1',
        projectName: 'Legacy Running',
        clientName: 'Client A',
        companyName: 'Company A',
        manager: 'Manager A',
        budget: 10000,
        startDate: now,
        deadline: now.add(const Duration(days: 5)),
        status: 'Running',
        description: 'Test description',
        createdAt: now,
      );
      expect(p1.canonicalStatus, ProjectStatus.inProgress);

      final p2 = p1.copyWith(status: 'Done');
      expect(p2.canonicalStatus, ProjectStatus.completed);
    });
  });

  group('2. Project Health Calculation Tests', () {
    final now = DateTime.now();

    test('Completed projects are always On Track', () {
      final completedProject = ProjectModel(
        id: '1',
        projectName: 'Completed Project',
        clientName: 'Client',
        companyName: 'Company',
        manager: 'Manager',
        budget: 5000,
        startDate: now.subtract(const Duration(days: 20)),
        deadline: now.subtract(const Duration(days: 2)), // Deadline past, but completed
        status: 'Completed',
        description: 'Completed test',
        createdAt: now,
      );
      expect(completedProject.health, ProjectHealth.onTrack);
      expect(completedProject.isOverdue, isFalse);
    });

    test('Past deadline with incomplete tasks is Overdue', () {
      final overdueProject = ProjectModel(
        id: '2',
        projectName: 'Overdue Project',
        clientName: 'Client',
        companyName: 'Company',
        manager: 'Manager',
        budget: 5000,
        startDate: now.subtract(const Duration(days: 20)),
        deadline: now.subtract(const Duration(days: 2)),
        status: 'In Progress',
        description: 'Overdue test',
        progress: 50,
        totalTasks: 10,
        completedTasks: 5,
        createdAt: now,
      );
      expect(overdueProject.health, ProjectHealth.overdue);
      expect(overdueProject.isOverdue, isTrue);
    });

    test('Approaching deadline with low progress is At Risk', () {
      final atRiskProject = ProjectModel(
        id: '3',
        projectName: 'At Risk Project',
        clientName: 'Client',
        companyName: 'Company',
        manager: 'Manager',
        budget: 5000,
        startDate: now.subtract(const Duration(days: 10)),
        deadline: now.add(const Duration(days: 2)), // 2 days left
        status: 'In Progress',
        description: 'At risk test',
        progress: 10, // low progress (<30%)
        totalTasks: 10,
        completedTasks: 1,
        createdAt: now,
      );
      expect(atRiskProject.health, ProjectHealth.atRisk);
      expect(atRiskProject.isOverdue, isFalse);
    });

    test('Healthy progress and healthy deadline is On Track', () {
      final onTrackProject = ProjectModel(
        id: '4',
        projectName: 'On Track Project',
        clientName: 'Client',
        companyName: 'Company',
        manager: 'Manager',
        budget: 5000,
        startDate: now.subtract(const Duration(days: 10)),
        deadline: now.add(const Duration(days: 15)),
        status: 'In Progress',
        description: 'On track test',
        progress: 60,
        totalTasks: 10,
        completedTasks: 6,
        createdAt: now,
      );
      expect(onTrackProject.health, ProjectHealth.onTrack);
    });
  });

  group('3. Employee Project Data Leak Prevention & Authorization', () {
    final now = DateTime.now();
    final pAuth = ProjectModel(
      id: 'P-1',
      projectName: 'Assigned Project',
      clientName: 'Client 1',
      companyName: 'Company 1',
      manager: 'Manager X',
      budget: 20000,
      startDate: now,
      deadline: now.add(const Duration(days: 10)),
      status: 'In Progress',
      description: 'Assigned project',
      createdAt: now,
      members: [
        ProjectMemberModel(
          id: 1,
          projectId: 1,
          employeeId: 'EMP-001',
          employeeName: 'Alice Engineer',
          createdAt: now,
        ),
      ],
    );

    final pUnrelated = ProjectModel(
      id: 'P-2',
      projectName: 'Unrelated Company Project',
      clientName: 'Client 2',
      companyName: 'Company 2',
      manager: 'Manager Y',
      budget: 1000000,
      startDate: now,
      deadline: now.add(const Duration(days: 30)),
      status: 'In Progress',
      description: 'Unrelated company project',
      createdAt: now,
      members: [
        ProjectMemberModel(
          id: 2,
          projectId: 2,
          employeeId: 'EMP-999',
          employeeName: 'Other Person',
          createdAt: now,
        ),
      ],
    );

    final aliceUser = UserModel(
      uid: 'u1',
      email: 'alice@company.com',
      name: 'Alice Engineer',
      role: 'Employee',
      employeeId: 'EMP-001',
    );

    final newHireUser = UserModel(
      uid: 'u2',
      email: 'newhire@company.com',
      name: 'New Hire',
      role: 'Employee',
      employeeId: 'EMP-NEW',
    );

    test('Employee with assigned project only sees assigned project', () {
      final containerRef = ProviderContainer(
        overrides: [
          projectsProvider.overrideWith((ref) => FakeProjectsNotifier([pAuth, pUnrelated])),
          currentUserProvider.overrideWith((ref) => FakeCurrentUserNotifier(AsyncValue.data(aliceUser))),
          projectTasksProvider.overrideWith((ref) => FakeProjectTasksNotifier([])),
        ],
      );

      final employeeProjects = containerRef.read(employeeProjectsProvider);
      expect(employeeProjects.length, 1);
      expect(employeeProjects.first.id, 'P-1');
      expect(employeeProjects.any((p) => p.id == 'P-2'), isFalse);
    });

    test('CRITICAL P0: Employee with NO projects receives EMPTY list (NEVER all company projects)', () {
      final containerRef = ProviderContainer(
        overrides: [
          projectsProvider.overrideWith((ref) => FakeProjectsNotifier([pAuth, pUnrelated])),
          currentUserProvider.overrideWith((ref) => FakeCurrentUserNotifier(AsyncValue.data(newHireUser))),
          projectTasksProvider.overrideWith((ref) => FakeProjectTasksNotifier([])),
        ],
      );

      final employeeProjects = containerRef.read(employeeProjectsProvider);
      // MUST be empty, must NOT fallback to [pAuth, pUnrelated]!
      expect(employeeProjects.isEmpty, isTrue);
    });
  });

  group('4. Role-based Budget Visibility', () {
    final now = DateTime.now();
    final project = ProjectModel(
      id: 'P-1',
      projectName: 'Secret Budget Project',
      clientName: 'Client',
      companyName: 'Company',
      manager: 'Manager Bob',
      managerId: 'EMP-MGR',
      budget: 500000,
      startDate: now,
      deadline: now.add(const Duration(days: 10)),
      status: 'In Progress',
      description: 'Budget visibility test',
      createdAt: now,
    );

    final adminUser = UserModel(
      uid: 'u-admin',
      email: 'admin@company.com',
      name: 'Admin User',
      role: 'Admin',
      employeeId: 'EMP-ADMIN',
    );

    final mgrUser = UserModel(
      uid: 'u-mgr',
      email: 'bob@company.com',
      name: 'Manager Bob',
      role: 'Employee',
      employeeId: 'EMP-MGR',
    );

    final regularUser = UserModel(
      uid: 'u-reg',
      email: 'reg@company.com',
      name: 'Regular Dev',
      role: 'Employee',
      employeeId: 'EMP-REGULAR',
    );

    test('Admin role can view project budget', () {
      final containerRef = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWith((ref) => FakeCurrentUserNotifier(AsyncValue.data(adminUser))),
        ],
      );

      final canView = containerRef.read(canViewProjectBudgetProvider(project));
      expect(canView, isTrue);
    });

    test('Project Manager can view their own project budget', () {
      final containerRef = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWith((ref) => FakeCurrentUserNotifier(AsyncValue.data(mgrUser))),
        ],
      );

      final canView = containerRef.read(canViewProjectBudgetProvider(project));
      expect(canView, isTrue);
    });

    test('Unauthorized regular employee CANNOT view project budget', () {
      final containerRef = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWith((ref) => FakeCurrentUserNotifier(AsyncValue.data(regularUser))),
        ],
      );

      final canView = containerRef.read(canViewProjectBudgetProvider(project));
      expect(canView, isFalse);
    });
  });

  group('5. Employee Project Board Permissions (Read-only for others)', () {
    final now = DateTime.now();
    final myTask = ProjectTask(
      id: 'T-1',
      projectId: 'P-1',
      title: 'My Own Task',
      description: 'My task description',
      assignedTo: 'Alice',
      status: 'In Progress',
      priority: 'High',
      createdAt: now,
    );

    final otherTask = ProjectTask(
      id: 'T-2',
      projectId: 'P-1',
      title: 'Bob Task',
      description: 'Bob task description',
      assignedTo: 'Bob',
      status: 'In Progress',
      priority: 'Medium',
      createdAt: now,
    );

    testWidgets('Non-admin user can drag their own task but not others', (tester) async {
      final aliceUser = UserModel(
        uid: 'u1',
        email: 'alice@company.com',
        name: 'Alice',
        role: 'Employee',
        employeeId: 'EMP-ALICE',
      );

      final container = ProviderScope(
        overrides: [
          currentUserProvider.overrideWith((ref) => FakeCurrentUserNotifier(AsyncValue.data(aliceUser))),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 1000,
              height: 700,
              child: ProjectKanbanBoard(
                projectId: 'P-1',
                tasks: [myTask, otherTask],
                isAdmin: false,
                currentEmployeeName: 'Alice',
                onTaskStatusChanged: (taskId, newStatus, {notes}) {},
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(container);
      await tester.pumpAndSettle();

      // "My Own Task" is Draggable
      final myTaskFinder = find.text('My Own Task');
      expect(myTaskFinder, findsOneWidget);
      final myDraggable = find.ancestor(
        of: myTaskFinder,
        matching: find.byType(Draggable<ProjectTask>),
      );
      expect(myDraggable, findsOneWidget);

      // "Bob Task" should NOT have Draggable for non-admin Alice
      final bobTaskFinder = find.text('Bob Task');
      expect(bobTaskFinder, findsOneWidget);
      final bobDraggable = find.ancestor(
        of: bobTaskFinder,
        matching: find.byType(Draggable<ProjectTask>),
      );
      expect(bobDraggable, findsNothing);
    });
  });

  group('6. Kanban Smart Column Grouping (Your Tasks vs Team Tasks)', () {
    final now = DateTime.now();
    final myTask = ProjectTask(
      id: 'T-1',
      projectId: 'P-1',
      title: 'Alice Task',
      description: 'Alice task description',
      assignedTo: 'Alice',
      status: 'In Progress',
      priority: 'High',
      createdAt: now,
    );
    final bobTask = ProjectTask(
      id: 'T-2',
      projectId: 'P-1',
      title: 'Bob Task',
      description: 'Bob task description',
      assignedTo: 'Bob',
      status: 'In Progress',
      priority: 'Medium',
      createdAt: now,
    );

    testWidgets('Displays YOUR TASKS header and TEAM TASKS header in employee view', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      final aliceUser = UserModel(
        uid: 'u1',
        email: 'alice@company.com',
        name: 'Alice',
        role: 'Employee',
        employeeId: 'EMP-ALICE',
      );

      final container = ProviderScope(
        overrides: [
          currentUserProvider.overrideWith((ref) => FakeCurrentUserNotifier(AsyncValue.data(aliceUser))),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 1400,
              height: 900,
              child: ProjectKanbanBoard(
                projectId: 'P-1',
                tasks: [myTask, bobTask],
                isAdmin: false,
                currentEmployeeName: 'Alice',
                onTaskStatusChanged: (taskId, newStatus, {notes}) {},
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(container);
      await tester.pumpAndSettle();

      expect(find.textContaining('YOUR TASKS'), findsWidgets);
      expect(find.textContaining('TEAM TASKS'), findsWidgets);
      expect(find.text('Read-only'), findsWidgets);
    });
  });

  group('7. Maker-Checker Review & Rework Flow', () {
    final now = DateTime.now();
    final reviewTask = ProjectTask(
      id: 'T-REV',
      projectId: 'P-1',
      title: 'Ready for Review Task',
      description: 'Please review my work',
      assignedTo: 'Alice',
      status: 'Review',
      priority: 'High',
      createdAt: now,
    );

    testWidgets('Project Manager sees Approve and Rework buttons on Review tasks', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      final mgrUser = UserModel(
        uid: 'u2',
        email: 'manager@company.com',
        name: 'Manager',
        role: 'Employee',
      );

      final container = ProviderScope(
        overrides: [
          currentUserProvider.overrideWith((ref) => FakeCurrentUserNotifier(AsyncValue.data(mgrUser))),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 1400,
              height: 900,
              child: ProjectKanbanBoard(
                projectId: 'P-1',
                tasks: [reviewTask],
                isAdmin: false,
                isProjectManager: true,
                currentEmployeeName: 'Manager',
                onTaskStatusChanged: (taskId, newStatus, {notes}) {},
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(container);
      await tester.pumpAndSettle();

      expect(find.widgetWithText(ElevatedButton, 'Approve'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Rework'), findsOneWidget);
      expect(find.text('Under Review...'), findsNothing);
    });

    testWidgets('Regular employee sees Under Review and cannot self-approve', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      final regUser = UserModel(
        uid: 'u1',
        email: 'alice@company.com',
        name: 'Alice',
        role: 'Employee',
      );

      final container = ProviderScope(
        overrides: [
          currentUserProvider.overrideWith((ref) => FakeCurrentUserNotifier(AsyncValue.data(regUser))),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 1400,
              height: 900,
              child: ProjectKanbanBoard(
                projectId: 'P-1',
                tasks: [reviewTask],
                isAdmin: false,
                isProjectManager: false,
                currentEmployeeName: 'Alice',
                onTaskStatusChanged: (taskId, newStatus, {notes}) {},
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(container);
      await tester.pumpAndSettle();

      expect(find.text('Under Review...'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Approve'), findsNothing);
      expect(find.widgetWithText(OutlinedButton, 'Rework'), findsNothing);
    });

    testWidgets('Rework task displays amber feedback note banner', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      final reworkTask = ProjectTask(
        id: 'T-REW',
        projectId: 'P-1',
        title: 'Needs Fix Task',
        description: 'Needs rework',
        assignedTo: 'Alice',
        status: 'Rework',
        rejectionReason: 'Mobile responsive alignment needs fix',
        priority: 'High',
        createdAt: now,
      );

      final container = ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 1400,
              height: 900,
              child: ProjectKanbanBoard(
                projectId: 'P-1',
                tasks: [reworkTask],
                isAdmin: false,
                currentEmployeeName: 'Alice',
                onTaskStatusChanged: (taskId, newStatus, {notes}) {},
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(container);
      await tester.pumpAndSettle();

      expect(find.textContaining('Rework Note: Mobile responsive alignment needs fix'), findsOneWidget);
    });
  });
}
