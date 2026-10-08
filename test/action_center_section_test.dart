import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:project_office/models/leave_request_model.dart';
import 'package:project_office/providers/leave_provider.dart';
import 'package:project_office/widgets/dashboard/action_center_section.dart';

class MockAdminLeavesNotifier extends AdminLeavesNotifier {
  final List<LeaveRequestModel> leaves;
  MockAdminLeavesNotifier(this.leaves);

  @override
  Future<List<LeaveRequestModel>> build() async => leaves;
}

void main() {
  group('Leave Overview Card Unit & Visual Tests', () {
    testWidgets('1. Leave Overview renders header, two tabs, and View All Details', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 800,
                height: 600,
                child: ActionCenterSection(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Leave Overview'), findsOneWidget);
      expect(find.textContaining('Pending Requests'), findsOneWidget);
      expect(find.textContaining('On Leave Today'), findsOneWidget);
      expect(find.textContaining('Upcoming Leaves'), findsOneWidget);
      expect(find.text('View All Details'), findsOneWidget);

      // Old Action Center items must NOT exist
      expect(find.text('Action Center'), findsNothing);
      expect(find.text('Lead Follow-ups'), findsNothing);
      expect(find.text('Pending Tickets'), findsNothing);
      expect(find.text('Employee Verification'), findsNothing);
      expect(find.text('Pending Feedback'), findsNothing);
    });

    testWidgets('2. Tab-specific date selector visibility & switching', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 800,
                height: 600,
                child: ActionCenterSection(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pending tab is active by default -> Date selector controls should NOT be visible
      expect(find.byKey(const ValueKey('leave_overview_prev_date_button')), findsNothing);
      expect(find.byKey(const ValueKey('leave_overview_next_date_button')), findsNothing);

      // Switch to On Leave Today tab
      final onLeaveTab = find.textContaining('On Leave Today');
      expect(onLeaveTab, findsOneWidget);
      await tester.tap(onLeaveTab);
      await tester.pumpAndSettle();

      // Date selector controls MUST now be visible with default 'Today'
      expect(find.byKey(const ValueKey('leave_overview_prev_date_button')), findsOneWidget);
      expect(find.byKey(const ValueKey('leave_overview_next_date_button')), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      // No reset button when viewing today
      expect(find.byKey(const ValueKey('leave_overview_today_reset_button')), findsNothing);

      // Switch back to Pending Requests tab -> Date selector must disappear
      await tester.tap(find.textContaining('Pending Requests'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('leave_overview_prev_date_button')), findsNothing);
      expect(find.byKey(const ValueKey('leave_overview_next_date_button')), findsNothing);

      // Switch to Upcoming Leaves tab -> Date selector must also be absent
      await tester.tap(find.textContaining('Upcoming Leaves'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('leave_overview_prev_date_button')), findsNothing);
      expect(find.byKey(const ValueKey('leave_overview_next_date_button')), findsNothing);
    });

    testWidgets('3. Date navigation: previous, next, and Today reset behavior', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 800,
                height: 600,
                child: ActionCenterSection(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Go to On Leave Today tab
      await tester.tap(find.textContaining('On Leave Today'));
      await tester.pumpAndSettle();

      final now = DateTime.now();
      final yesterday = DateTime(now.year, now.month, now.day - 1);
      final yesterdayStr = DateFormat('MMM d').format(yesterday);

      // Tap Previous day (‹)
      await tester.tap(find.byKey(const ValueKey('leave_overview_prev_date_button')));
      await tester.pumpAndSettle();

      // Label should now be 'Yesterday'
      expect(find.text('Yesterday'), findsOneWidget);
      // Tab label should change from 'On Leave Today' to 'On Leave · <Date>'
      expect(find.textContaining('On Leave · $yesterdayStr'), findsOneWidget);
      // 'Today' reset button should appear
      expect(find.byKey(const ValueKey('leave_overview_today_reset_button')), findsOneWidget);

      // Tap 'Today' reset button
      await tester.tap(find.byKey(const ValueKey('leave_overview_today_reset_button')));
      await tester.pumpAndSettle();

      // Label returns to 'Today'
      expect(find.text('Today'), findsOneWidget);
      expect(find.textContaining('On Leave Today'), findsOneWidget);
      expect(find.byKey(const ValueKey('leave_overview_today_reset_button')), findsNothing);

      // Tap Next day (›)
      final tomorrow = DateTime(now.year, now.month, now.day + 1);
      final tomorrowStr = DateFormat('MMM d').format(tomorrow);

      await tester.tap(find.byKey(const ValueKey('leave_overview_next_date_button')));
      await tester.pumpAndSettle();

      // Label should now be 'Tomorrow'
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.textContaining('On Leave · $tomorrowStr'), findsOneWidget);
      expect(find.byKey(const ValueKey('leave_overview_today_reset_button')), findsOneWidget);
    });

    testWidgets('4. Approved date-range filtering, excluding pending/rejected leaves, and empty states', (tester) async {
      final now = DateTime.now();
      final todayMidnight = DateTime(now.year, now.month, now.day);
      final yesterdayMidnight = DateTime(now.year, now.month, now.day - 1);
      final tomorrowMidnight = DateTime(now.year, now.month, now.day + 1);

      final testLeaves = [
        // 1. Approved leave covering yesterday and today (2 days)
        LeaveRequestModel(
          id: 101,
          employeeId: 'EMP001',
          employeeName: 'Rahul Sharma',
          leaveType: 'Casual Leave',
          fromDate: yesterdayMidnight,
          toDate: todayMidnight,
          totalDays: 2.0,
          reason: 'Personal work',
          status: 'Approved',
          appliedOn: todayMidnight.subtract(const Duration(days: 3)),
        ),
        // 2. Approved leave for tomorrow only (1 day)
        LeaveRequestModel(
          id: 102,
          employeeId: 'EMP002',
          employeeName: 'Priya Patel',
          leaveType: 'Sick Leave',
          fromDate: tomorrowMidnight,
          toDate: tomorrowMidnight,
          totalDays: 1.0,
          reason: 'Fever',
          status: 'Approved',
          appliedOn: todayMidnight.subtract(const Duration(days: 2)),
        ),
        // 3. Pending leave covering today (must NOT appear on On Leave tab)
        LeaveRequestModel(
          id: 103,
          employeeId: 'EMP003',
          employeeName: 'Amit Kumar',
          leaveType: 'Casual Leave',
          fromDate: todayMidnight,
          toDate: todayMidnight,
          totalDays: 1.0,
          reason: 'Pending request',
          status: 'Pending',
          appliedOn: todayMidnight,
        ),
        // 4. Rejected leave covering today (must NOT appear on On Leave tab)
        LeaveRequestModel(
          id: 104,
          employeeId: 'EMP004',
          employeeName: 'Sneha Verma',
          leaveType: 'Casual Leave',
          fromDate: todayMidnight,
          toDate: todayMidnight,
          totalDays: 1.0,
          reason: 'Rejected request',
          status: 'Rejected',
          appliedOn: todayMidnight.subtract(const Duration(days: 1)),
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminLeavesProvider.overrideWith(() => MockAdminLeavesNotifier(testLeaves)),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 800,
                height: 600,
                child: ActionCenterSection(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pending tab: 1 pending request (Amit Kumar)
      expect(find.textContaining('Pending Requests  1'), findsOneWidget);
      expect(find.text('Amit Kumar'), findsOneWidget);

      // On Leave tab: 1 approved request covering today (Rahul Sharma)
      expect(find.textContaining('On Leave Today  1'), findsOneWidget);

      // Switch to On Leave Today tab
      await tester.tap(find.textContaining('On Leave Today'));
      await tester.pumpAndSettle();

      // Rahul Sharma should be displayed
      expect(find.text('Rahul Sharma'), findsOneWidget);
      expect(find.textContaining('Casual Leave · 2 Days'), findsOneWidget);

      // Excluded: Priya Patel (tomorrow), Amit Kumar (pending), Sneha Verma (rejected)
      expect(find.text('Priya Patel'), findsNothing);
      expect(find.text('Sneha Verma'), findsNothing);

      // Navigate to Yesterday: Rahul Sharma should still be on leave (fromDate <= yesterday <= toDate)
      await tester.tap(find.byKey(const ValueKey('leave_overview_prev_date_button')));
      await tester.pumpAndSettle();
      expect(find.text('Rahul Sharma'), findsOneWidget);
      expect(find.textContaining('On Leave · ${DateFormat('MMM d').format(yesterdayMidnight)}  1'), findsOneWidget);

      // Navigate to 2 days ago: No leaves exist for 2 days ago -> Empty state for other date
      await tester.tap(find.byKey(const ValueKey('leave_overview_prev_date_button')));
      await tester.pumpAndSettle();
      expect(find.text('Rahul Sharma'), findsNothing);
      expect(find.text('No employees are on leave'), findsOneWidget);
      expect(find.text('No approved leave is scheduled for this date.'), findsOneWidget);

      // Reset to Today
      await tester.tap(find.byKey(const ValueKey('leave_overview_today_reset_button')));
      await tester.pumpAndSettle();
      expect(find.text('Rahul Sharma'), findsOneWidget);

      // Navigate to Tomorrow: Priya Patel should appear, Rahul Sharma should NOT
      await tester.tap(find.byKey(const ValueKey('leave_overview_next_date_button')));
      await tester.pumpAndSettle();
      expect(find.text('Rahul Sharma'), findsNothing);
      expect(find.text('Priya Patel'), findsOneWidget);
      expect(find.textContaining('Sick Leave · 1 Day'), findsOneWidget);
      expect(find.textContaining('On Leave · ${DateFormat('MMM d').format(tomorrowMidnight)}  1'), findsOneWidget);

      // Switch to Upcoming Leaves tab
      await tester.tap(find.textContaining('Upcoming Leaves'));
      await tester.pumpAndSettle();

      // Only Priya Patel (approved, future) should appear
      expect(find.textContaining('Upcoming Leaves  1'), findsOneWidget);
      expect(find.text('Priya Patel'), findsOneWidget);
      expect(find.textContaining('Sick Leave · 1 Day'), findsOneWidget);
      expect(find.text('Starts ${DateFormat('MMM d').format(tomorrowMidnight)}'), findsOneWidget);

      // Rahul Sharma (leave ends today), Amit Kumar (pending), Sneha Verma (rejected) must NOT appear
      expect(find.text('Rahul Sharma'), findsNothing);
      expect(find.text('Amit Kumar'), findsNothing);
      expect(find.text('Sneha Verma'), findsNothing);
    });

    testWidgets('5. Hover over leave items applies hover interaction cleanly', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 800,
                height: 600,
                child: ActionCenterSection(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      await gesture.moveTo(tester.getCenter(find.text('Leave Overview')));
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });
}

