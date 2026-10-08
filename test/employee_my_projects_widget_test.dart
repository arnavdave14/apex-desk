import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:project_office/models/project_model.dart';
import 'package:project_office/providers/projects_provider.dart';
import 'package:project_office/widgets/employee/employee_my_projects_widget.dart';

void main() {
  final now = DateTime.now();
  final yesterday = now.subtract(const Duration(days: 2));
  final today = now;
  final futureDate = now.add(const Duration(days: 10));

  final sampleProjects = [
    ProjectModel(
      id: 'PROJ-101',
      projectName: 'Project Alpha',
      clientName: 'Acme Corp',
      companyName: 'ApexDesk',
      manager: 'John Manager',
      budget: 50000,
      startDate: yesterday.subtract(const Duration(days: 10)),
      deadline: yesterday,
      status: 'In Progress',
      description: 'Test overdue project',
      progress: 60.0,
      totalTasks: 10,
      completedTasks: 6,
      createdAt: now,
    ),
    ProjectModel(
      id: 'PROJ-102',
      projectName: 'Project Beta',
      clientName: 'Beta Corp',
      companyName: 'ApexDesk',
      manager: 'Jane Manager',
      budget: 30000,
      startDate: today.subtract(const Duration(days: 5)),
      deadline: today,
      status: 'In Progress',
      description: 'Test due today project',
      progress: 40.0,
      totalTasks: 5,
      completedTasks: 2,
      createdAt: now,
    ),
    ProjectModel(
      id: 'PROJ-103',
      projectName: 'Project Gamma',
      clientName: 'Gamma Corp',
      companyName: 'ApexDesk',
      manager: 'Bob Manager',
      budget: 80000,
      startDate: today,
      deadline: futureDate,
      status: 'In Progress',
      description: 'Test future project',
      progress: 10.0,
      totalTasks: 8,
      completedTasks: 1,
      createdAt: now,
    ),
  ];

  Widget buildTestApp({
    required List<ProjectModel> projects,
    required GoRouter router,
    double width = 800,
    double height = 600,
  }) {
    return ProviderScope(
      overrides: [
        employeeProjectsProvider.overrideWithValue(projects),
      ],
      child: MaterialApp.router(
        routerConfig: router,
      ),
    );
  }

  group('EmployeeMyProjectsWidget Unit & Interaction Tests', () {
    testWidgets('1. Project card tap navigates to /employee/projects/{id}', (tester) async {
      String? navigatedLocation;

      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(
              body: SizedBox(
                width: 800,
                height: 600,
                child: EmployeeMyProjectsWidget(),
              ),
            ),
          ),
          GoRoute(
            path: '/employee/projects/:projectId',
            builder: (context, state) {
              navigatedLocation = state.uri.toString();
              return const Scaffold(body: Text('Project Detail Screen'));
            },
          ),
        ],
      );

      await tester.pumpWidget(buildTestApp(projects: sampleProjects, router: router));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Project Alpha'));
      await tester.pumpAndSettle();

      expect(navigatedLocation, '/employee/projects/PROJ-101');
    });

    testWidgets('2. View All navigates to /employee/projects', (tester) async {
      String? navigatedLocation;

      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(
              body: SizedBox(
                width: 800,
                height: 600,
                child: EmployeeMyProjectsWidget(),
              ),
            ),
          ),
          GoRoute(
            path: '/employee/projects',
            builder: (context, state) {
              navigatedLocation = state.uri.toString();
              return const Scaffold(body: Text('Projects List Screen'));
            },
          ),
        ],
      );

      await tester.pumpWidget(buildTestApp(projects: sampleProjects, router: router));
      await tester.pumpAndSettle();

      await tester.tap(find.text('View All'));
      await tester.pumpAndSettle();

      expect(navigatedLocation, '/employee/projects');
    });

    testWidgets('3. Hover interaction applies status border/shadow without grey background', (tester) async {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(
              body: SizedBox(
                width: 800,
                height: 600,
                child: EmployeeMyProjectsWidget(),
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(buildTestApp(projects: sampleProjects, router: router));
      await tester.pumpAndSettle();

      final gestureFinder = find.ancestor(
        of: find.text('Project Alpha'),
        matching: find.byType(GestureDetector),
      );
      expect(gestureFinder, findsOneWidget);

      final animatedContainerFinder = find.descendant(
        of: gestureFinder,
        matching: find.byType(AnimatedContainer),
      );
      expect(animatedContainerFinder, findsOneWidget);

      final initialContainer = tester.widget<AnimatedContainer>(animatedContainerFinder);
      final initialDeco = initialContainer.decoration as BoxDecoration;
      // Normal background in light mode should NOT be dull grey Color(0xFFF8FAFC)
      expect(initialDeco.color, isNot(const Color(0xFFF8FAFC)));

      // Hover gesture
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      await gesture.moveTo(tester.getCenter(find.text('Project Alpha')));
      await tester.pumpAndSettle();

      final hoveredContainer = tester.widget<AnimatedContainer>(animatedContainerFinder);
      final hoveredDeco = hoveredContainer.decoration as BoxDecoration;

      // Hover background in light mode remains clean white, not grey
      expect(hoveredDeco.color, Colors.white);
      // Hover decoration adds elevation shadow and status border
      expect(hoveredDeco.boxShadow, isNotEmpty);

      await gesture.removePointer();
    });

    testWidgets('5. Overdue project shows overdue indication', (tester) async {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(
              body: SizedBox(
                width: 800,
                height: 600,
                child: EmployeeMyProjectsWidget(),
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(buildTestApp(projects: sampleProjects, router: router));
      await tester.pumpAndSettle();

      expect(find.textContaining('Overdue'), findsOneWidget);
    });

    testWidgets('6. Due-today project shows due-today indication', (tester) async {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(
              body: SizedBox(
                width: 800,
                height: 600,
                child: EmployeeMyProjectsWidget(),
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(buildTestApp(projects: sampleProjects, router: router));
      await tester.pumpAndSettle();

      expect(find.text('Due Today'), findsOneWidget);
    });

    testWidgets('7. Future project retains normal due-date behavior & task ratio', (tester) async {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(
              body: SizedBox(
                width: 800,
                height: 600,
                child: EmployeeMyProjectsWidget(),
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(buildTestApp(projects: sampleProjects, router: router));
      await tester.pumpAndSettle();

      expect(find.textContaining('Due '), findsWidgets);
      expect(find.text('6/10 Tasks • 60%'), findsOneWidget);
      expect(find.text('2/5 Tasks • 40%'), findsOneWidget);
      expect(find.text('1/8 Tasks • 12%'), findsOneWidget);
    });

    testWidgets('8. Empty project state renders correctly', (tester) async {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(
              body: SizedBox(
                width: 800,
                height: 600,
                child: EmployeeMyProjectsWidget(),
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(buildTestApp(projects: [], router: router));
      await tester.pumpAndSettle();

      expect(find.text('No assigned projects.'), findsOneWidget);
    });

    testWidgets('9. Narrow/mobile layout (width 400) does not overflow', (tester) async {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(
              body: SizedBox(
                width: 400,
                height: 600,
                child: EmployeeMyProjectsWidget(),
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(buildTestApp(projects: sampleProjects, router: router));
      await tester.pumpAndSettle();

      expect(find.text('My Projects'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
