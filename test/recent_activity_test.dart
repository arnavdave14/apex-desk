import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:project_office/models/activity_log_model.dart';
import 'package:project_office/providers/activity_log_provider.dart';
import 'package:project_office/widgets/dashboard/recent_activity_section.dart';
import 'package:project_office/widgets/employee/employee_recent_activity_widget.dart';

class TestActivityLogNotifier extends ActivityLogNotifier {
  TestActivityLogNotifier(List<ActivityLogModel> initial) {
    state = initial;
  }

  void setTestLogs(List<ActivityLogModel> logs) {
    state = logs;
  }
}

void main() {
  final sampleLogs = [
    ActivityLogModel(
      id: 'log-1',
      module: 'Task Management',
      description: 'Completed task: Project Documentation',
      performedBy: 'Rahul Sharma',
      timestamp: DateTime.now().subtract(const Duration(minutes: 5)),
    ),
    ActivityLogModel(
      id: 'log-2',
      module: 'Lead Management',
      description: 'Added new lead: Acme Corp',
      performedBy: 'Priya Singh',
      timestamp: DateTime.now().subtract(const Duration(hours: 2)),
    ),
  ];

  Widget buildWidget(Widget child, {List<ActivityLogModel>? initialLogs}) {
    final notifier = TestActivityLogNotifier(initialLogs ?? []);
    return ProviderScope(
      overrides: [
        activityLogProvider.overrideWith((ref) => notifier),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: child),
        ),
      ),
    );
  }

  group('Recent Activity Frontend Tests', () {
    testWidgets('9. Provider loads and holds activity records', (tester) async {
      final container = ProviderContainer(
        overrides: [
          activityLogProvider.overrideWith((ref) => TestActivityLogNotifier(sampleLogs)),
        ],
      );

      final logs = container.read(activityLogProvider);
      expect(logs.length, equals(2));
      expect(logs.first.description, contains('Completed task'));
    });

    testWidgets('10. Admin RecentActivitySection renders returned activity rows', (tester) async {
      await tester.pumpWidget(buildWidget(const RecentActivitySection(), initialLogs: sampleLogs));
      await tester.pumpAndSettle();

      expect(find.text("Recent Activity"), findsOneWidget);
      expect(find.text('Completed task: Project Documentation'), findsOneWidget);
      expect(find.text('By Rahul Sharma'), findsOneWidget);
      expect(find.text('Added new lead: Acme Corp'), findsOneWidget);
      expect(find.text('By Priya Singh'), findsOneWidget);
    });

    testWidgets('10b. EmployeeRecentActivityWidget renders returned activity rows', (tester) async {
      await tester.pumpWidget(buildWidget(const EmployeeRecentActivityWidget(), initialLogs: sampleLogs));
      await tester.pumpAndSettle();

      expect(find.text("Recent Activity"), findsOneWidget);
      expect(find.text('2 events'), findsOneWidget);
      expect(find.text('Completed task: Project Documentation'), findsOneWidget);
      expect(find.text('Added new lead: Acme Corp'), findsOneWidget);
    });

    testWidgets('11. Empty state renders cleanly when no activity exists', (tester) async {
      await tester.pumpWidget(buildWidget(const RecentActivitySection(), initialLogs: []));
      await tester.pumpAndSettle();

      expect(find.text("No recent activity."), findsOneWidget);
    });

    testWidgets('12. Optimistic addLog appends log to provider state', (tester) async {
      final notifier = TestActivityLogNotifier([]);
      final container = ProviderContainer(
        overrides: [
          activityLogProvider.overrideWith((ref) => notifier),
        ],
      );

      expect(container.read(activityLogProvider), isEmpty);

      notifier.addLog(
        module: 'Task Management',
        description: 'Created new task: Code Review',
        performedBy: 'Rahul Sharma',
      );

      final updatedLogs = container.read(activityLogProvider);
      expect(updatedLogs.length, equals(1));
      expect(updatedLogs.first.description, equals('Created new task: Code Review'));
      expect(updatedLogs.first.module, equals('Task Management'));
    });
  });
}
