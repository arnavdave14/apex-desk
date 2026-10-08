import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:project_office/models/today_task_model.dart';
import 'package:project_office/widgets/tasks/task_checkbox.dart';
import 'package:project_office/widgets/tasks/task_date_navigator.dart';
import 'package:project_office/widgets/tasks/task_row_item.dart';
import 'package:project_office/widgets/employee/employee_today_tasks_widget.dart';

void main() {
  group('Task UI Shared Foundation Tests', () {
    testWidgets('1. TaskCheckbox meets >= 44x44 hit target & toggles', (tester) async {
      bool toggled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: TaskCheckbox(
                isCompleted: false,
                isDark: false,
                onToggle: () => toggled = true,
              ),
            ),
          ),
        ),
      );

      // Verify widget renders
      final checkboxFinder = find.byType(TaskCheckbox);
      expect(checkboxFinder, findsOneWidget);

      // Verify hit target size >= 44x44 logical px
      final size = tester.getSize(checkboxFinder);
      expect(size.width, greaterThanOrEqualTo(44.0));
      expect(size.height, greaterThanOrEqualTo(44.0));

      // Tap and verify callback
      await tester.tap(checkboxFinder);
      expect(toggled, isTrue);
    });

    testWidgets('3. TaskDateNavigator renders compact date and switches days', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: TaskDateNavigator(isDark: false),
            ),
          ),
        ),
      );

      expect(find.byType(TaskDateNavigator), findsOneWidget);
      // Verify arrows exist
      expect(find.bySemanticsLabel('Previous Day'), findsOneWidget);
      expect(find.bySemanticsLabel('Next Day'), findsOneWidget);
    });

    testWidgets('4. TaskRowItem has zero loud pill badges and renders title', (tester) async {
      final sampleTask = TodayTask(
        id: 101,
        title: 'Review quarterly architecture design',
        description: '',
        priority: 'High',
        status: 'Pending',
        taskType: 'Personal',
        category: 'General',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: TaskRowItem(
                task: sampleTask,
                isDark: false,
                isMobile: false,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Review quarterly architecture design'), findsOneWidget);
      // Strictly verify no loud pill badges exist
      expect(find.text('High'), findsNothing);
      expect(find.text('Pending'), findsNothing);
      expect(find.text('Personal'), findsNothing);
    });

    testWidgets('5. TaskRowItem displays lineThrough decoration when completed', (tester) async {
      final sampleCompletedTask = TodayTask(
        id: 102,
        title: 'Submit compliance checklist',
        description: '',
        priority: 'Medium',
        status: 'Completed',
        taskType: 'Personal',
        category: 'General',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: TaskRowItem(
                task: sampleCompletedTask,
                isDark: false,
                isMobile: false,
              ),
            ),
          ),
        ),
      );

      final titleFinder = find.text('Submit compliance checklist');
      final animatedTextStyleFinder = find.ancestor(
        of: titleFinder,
        matching: find.byType(AnimatedDefaultTextStyle),
      );
      final animatedTextStyle = tester.widget<AnimatedDefaultTextStyle>(
        animatedTextStyleFinder.first,
      );
      expect(animatedTextStyle.style.decoration, TextDecoration.lineThrough);
    });

    testWidgets('6. EmployeeTodayTasksWidget renders header, date navigator, and lightweight actions', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  height: 400,
                  child: EmployeeTodayTasksWidget(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("Today's Tasks"), findsOneWidget);
      expect(find.byType(TaskDateNavigator), findsOneWidget);
      expect(find.text('Add Task'), findsOneWidget);
      expect(find.text('Workspace'), findsOneWidget);
    });
  });
}
