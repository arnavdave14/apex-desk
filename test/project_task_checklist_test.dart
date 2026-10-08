import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateNotifier;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:project_office/models/project_model.dart';
import 'package:project_office/models/project_task_model.dart';
import 'package:project_office/providers/project_task_provider.dart';
import 'package:project_office/providers/employees_provider.dart';
import 'package:project_office/services/employee_service.dart';
import 'package:project_office/widgets/project/project_task_inspector_drawer.dart';
import 'package:project_office/widgets/project/add_edit_project_task_dialog.dart';

class FakeProjectTasksNotifier extends StateNotifier<List<ProjectTask>>
    implements ProjectTasksNotifier {
  FakeProjectTasksNotifier(super.state);

  String? updatedTitle;
  String? updatedDesc;

  @override
  Future<void> updateTask({
    required String taskId,
    String? title,
    String? description,
    String? assignedTo,
    String? assignedEmployeeName,
    DateTime? dueDate,
    String? status,
  }) async {
    updatedTitle = title;
    updatedDesc = description;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeEmployeesNotifier extends EmployeesNotifier {
  FakeEmployeesNotifier() : super(EmployeeService()) {
    state = [];
  }
}

void main() {
  final testProject = ProjectModel(
    id: 'proj-1',
    projectName: 'Enterprise Portal',
    clientName: 'Acme Corp',
    companyName: 'Acme Corp',
    manager: 'Alice',
    budget: 50000,
    startDate: DateTime(2025, 1, 1),
    deadline: DateTime(2025, 12, 31),
    status: 'In Progress',
    description: 'Project description',
    createdAt: DateTime(2025, 1, 1),
    members: [],
    teamMembers: ['Alice', 'Bob'],
  );

  final taskWith3Items = ProjectTask(
    id: '101',
    projectId: 'proj-1',
    title: '[TASK-101] Implement authentication flow',
    description:
        'Please build the auth system.\n\n### Checklist:\n- [ ] Design login UI\n- [x] Create API endpoints\n- [ ] Write unit tests\n\nTags: #UIUX #Backend',
    status: 'In Progress',
    priority: 'High',
    assignedTo: 'emp-1',
    assignedEmployeeName: 'Bob Dev',
    dueDate: DateTime(2025, 6, 1),
    createdAt: DateTime(2025, 1, 1),
  );

  final taskWithNoChecklist = ProjectTask(
    id: '102',
    projectId: 'proj-1',
    title: '[TASK-102] Simple documentation task',
    description: 'Just write some simple docs.',
    status: 'Pending',
    priority: 'Low',
    assignedTo: 'emp-2',
    assignedEmployeeName: 'Alice',
    dueDate: DateTime(2025, 6, 1),
    createdAt: DateTime(2025, 1, 1),
  );

  group('Task Details Drawer Checklist Tests', () {
    testWidgets('Displays exact parsed 3 checklist items and progress', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProjectTaskInspectorDrawer(
              task: taskWith3Items,
              isDark: false,
              onTaskStatusChanged: (taskId, status, {notes}) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check header count: 1 of 3 done
      expect(find.text('1 of 3 done'), findsOneWidget);

      // Verify the 3 actual item titles are rendered
      expect(find.text('Design login UI'), findsOneWidget);
      expect(find.text('Create API endpoints'), findsOneWidget);
      expect(find.text('Write unit tests'), findsOneWidget);

      // Verify description container only contains pure description
      expect(find.text('Please build the auth system.'), findsOneWidget);
      // Raw markdown headers should NOT be in the pure description
      expect(find.textContaining('### Checklist:'), findsNothing);
    });

    testWidgets('Displays empty state when no checklist items exist', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProjectTaskInspectorDrawer(
              task: taskWithNoChecklist,
              isDark: false,
              onTaskStatusChanged: (taskId, status, {notes}) {},
              onEditTask: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('0 of 0 done'), findsOneWidget);
      expect(find.text('No subtasks or checklist items added.'), findsOneWidget);
      expect(find.text('Add Items'), findsOneWidget);
    });
  });

  group('Edit Task Dialog Initialization & UI Tests', () {
    testWidgets('Populates 3 checklist items, parses tags, cleans description, styles Save Changes button', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeNotifier = FakeProjectTasksNotifier([taskWith3Items]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            projectTasksProvider.overrideWith((ref) => fakeNotifier),
            employeesProvider.overrideWith((ref) => FakeEmployeesNotifier()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ModernAddProjectTaskDialog(
                project: testProject,
                isDark: false,
                employeeName: 'Bob Dev',
                employeeId: 'emp-1',
                initialTask: taskWith3Items,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Checklist count shows (3)
      expect(find.text('SUBTASKS / CHECKLIST (3)'), findsOneWidget);

      // 2. All 3 checklist text fields are populated
      expect(find.text('Design login UI'), findsOneWidget);
      expect(find.text('Create API endpoints'), findsOneWidget);
      expect(find.text('Write unit tests'), findsOneWidget);

      // 3. Description field contains ONLY the clean description
      expect(find.text('Please build the auth system.'), findsOneWidget);
      expect(find.textContaining('### Checklist:'), findsNothing);
      expect(find.textContaining('Tags: #UIUX'), findsNothing);

      // 4. Save Changes button has check icon and 'Save Changes' label
      expect(find.text('Save Changes'), findsOneWidget);
      expect(find.byIcon(LucideIcons.check), findsOneWidget);

      // 5. Test saving and verifying serialization
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(fakeNotifier.updatedDesc, isNotNull);
      final desc = fakeNotifier.updatedDesc!;
      expect(desc.startsWith('Please build the auth system.'), isTrue);
      expect(desc.contains('### Checklist:\n- [ ] Design login UI\n- [x] Create API endpoints\n- [ ] Write unit tests'), isTrue);
      expect(desc.contains('Tags: #UIUX #Backend'), isTrue);

      // Verify no duplicates
      expect(RegExp(r'### Checklist:').allMatches(desc).length, 1);
      expect(RegExp(r'Tags:').allMatches(desc).length, 1);
    });

    testWidgets('Can delete a checklist item and save', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeNotifier = FakeProjectTasksNotifier([taskWith3Items]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            projectTasksProvider.overrideWith((ref) => fakeNotifier),
            employeesProvider.overrideWith((ref) => FakeEmployeesNotifier()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ModernAddProjectTaskDialog(
                project: testProject,
                isDark: false,
                employeeName: 'Bob Dev',
                employeeId: 'emp-1',
                initialTask: taskWith3Items,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find the remove icons in the checklist items
      final removeButtons = find.byTooltip('Remove');
      expect(removeButtons, findsNWidgets(3));

      // Remove the first item ('Design login UI')
      await tester.tap(removeButtons.first);
      await tester.pumpAndSettle();

      // Should now have 2 items
      expect(find.text('SUBTASKS / CHECKLIST (2)'), findsOneWidget);
      expect(find.text('Design login UI'), findsNothing);

      // Save
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      final desc = fakeNotifier.updatedDesc!;
      expect(desc.contains('Design login UI'), isFalse);
      expect(desc.contains('- [x] Create API endpoints'), isTrue);
      expect(desc.contains('- [ ] Write unit tests'), isTrue);
    });

    testWidgets('Can add a new checklist item and save', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeNotifier = FakeProjectTasksNotifier([taskWithNoChecklist]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            projectTasksProvider.overrideWith((ref) => fakeNotifier),
            employeesProvider.overrideWith((ref) => FakeEmployeesNotifier()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ModernAddProjectTaskDialog(
                project: testProject,
                isDark: false,
                employeeName: 'Alice',
                employeeId: 'emp-2',
                initialTask: taskWithNoChecklist,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SUBTASKS / CHECKLIST (0)'), findsOneWidget);

      // Tap 'Add Item'
      await tester.tap(find.text('Add Item'));
      await tester.pumpAndSettle();

      expect(find.text('SUBTASKS / CHECKLIST (1)'), findsOneWidget);

      // Enter text for new item
      final hintFinder = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'e.g. Test on mobile viewports');
      expect(hintFinder, findsOneWidget);
      await tester.enterText(hintFinder, 'Document API endpoints');
      await tester.pumpAndSettle();

      // Save
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      final desc = fakeNotifier.updatedDesc!;
      expect(desc.contains('### Checklist:\n- [ ] Document API endpoints'), isTrue);
    });
  });
}
