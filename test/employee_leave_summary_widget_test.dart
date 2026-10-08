import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:project_office/models/leave_request_model.dart';
import 'package:project_office/providers/leave_provider.dart';
import 'package:project_office/widgets/employee/employee_leave_summary_widget.dart';

class TestEmployeeLeavesNotifier extends EmployeeLeavesNotifier {
  final AsyncValue<List<LeaveRequestModel>> initialState;
  bool refreshCalled = false;

  TestEmployeeLeavesNotifier(this.initialState);

  @override
  Future<List<LeaveRequestModel>> build() async {
    if (initialState is AsyncError) {
      state = initialState;
      return Completer<List<LeaveRequestModel>>().future;
    }
    return initialState.value ?? [];
  }

  @override
  Future<void> refresh() async {
    refreshCalled = true;
  }
}

void main() {
  final now = DateTime.now();
  final futureDate1 = now.add(const Duration(days: 5));
  final futureDate2 = now.add(const Duration(days: 7));
  final pastDate = now.subtract(const Duration(days: 10));

  LeaveRequestModel createLeave({
    required int id,
    required String type,
    required String status,
    required double days,
    required DateTime from,
    required DateTime to,
  }) {
    return LeaveRequestModel(
      id: id,
      employeeId: 'EMP-001',
      employeeName: 'John Doe',
      leaveType: type,
      fromDate: from,
      toDate: to,
      totalDays: days,
      reason: 'Personal reason',
      status: status,
      appliedOn: now,
    );
  }

  Widget buildTestWidget({
    required AsyncValue<List<LeaveRequestModel>> state,
    TestEmployeeLeavesNotifier? notifier,
    GoRouter? router,
    double width = 800,
    double height = 600,
  }) {
    final testNotifier = notifier ?? TestEmployeeLeavesNotifier(state);
    final defaultRouter = router ??
        GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => const Scaffold(
                body: SizedBox(
                  width: 800,
                  height: 600,
                  child: EmployeeLeaveSummaryWidget(),
                ),
              ),
            ),
            GoRoute(
              path: '/employee/leave',
              builder: (context, state) =>
                  const Scaffold(body: Text('Apply Leave Screen')),
            ),
          ],
        );

    return ProviderScope(
      overrides: [
        employeeLeavesProvider.overrideWith(() => testNotifier),
      ],
      child: MaterialApp.router(
        routerConfig: defaultRouter,
      ),
    );
  }

  group('EmployeeLeaveSummaryWidget Unit & Visual Tests', () {
    testWidgets('1. Real Casual balance calculation (12 - 2 = 10 days remaining)', (tester) async {
      final leaves = [
        createLeave(
          id: 1,
          type: 'Casual Leave',
          status: 'Approved',
          days: 2,
          from: pastDate,
          to: pastDate,
        ),
      ];

      await tester.pumpWidget(buildTestWidget(state: AsyncData(leaves)));
      await tester.pumpAndSettle();

      expect(find.text('10 / 12 days'), findsOneWidget);
    });

    testWidgets('2. Real Sick balance calculation (8 - 3 = 5 days remaining)', (tester) async {
      final leaves = [
        createLeave(
          id: 2,
          type: 'Sick Leave',
          status: 'Approved',
          days: 3,
          from: pastDate,
          to: pastDate,
        ),
      ];

      await tester.pumpWidget(buildTestWidget(state: AsyncData(leaves)));
      await tester.pumpAndSettle();

      expect(find.text('5 / 8 days'), findsOneWidget);
    });

    testWidgets('3. Real Earned balance calculation (15 - 5 = 10 days remaining)', (tester) async {
      final leaves = [
        createLeave(
          id: 3,
          type: 'Earned Leave',
          status: 'Approved',
          days: 5,
          from: pastDate,
          to: pastDate,
        ),
      ];

      await tester.pumpWidget(buildTestWidget(state: AsyncData(leaves)));
      await tester.pumpAndSettle();

      expect(find.text('10 / 15 days'), findsOneWidget);
    });

    testWidgets('4. Single pending request banner displays correctly', (tester) async {
      final leaves = [
        createLeave(
          id: 4,
          type: 'Casual Leave',
          status: 'Pending',
          days: 2,
          from: futureDate1,
          to: futureDate2,
        ),
      ];

      await tester.pumpWidget(buildTestWidget(state: AsyncData(leaves)));
      await tester.pumpAndSettle();

      expect(find.text('Leave Request Pending'), findsOneWidget);
      expect(find.textContaining('1 request · Casual Leave · 2 days'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
    });

    testWidgets('5. Multiple pending requests banner displays correctly', (tester) async {
      final leaves = [
        createLeave(
          id: 5,
          type: 'Casual Leave',
          status: 'Pending',
          days: 2,
          from: futureDate1,
          to: futureDate1,
        ),
        createLeave(
          id: 6,
          type: 'Sick Leave',
          status: 'Pending',
          days: 1,
          from: futureDate2,
          to: futureDate2,
        ),
      ];

      await tester.pumpWidget(buildTestWidget(state: AsyncData(leaves)));
      await tester.pumpAndSettle();

      expect(find.text('Leave Requests Pending'), findsOneWidget);
      expect(find.text('2 requests awaiting approval'), findsOneWidget);
      expect(find.text('Pending (2)'), findsOneWidget);
    });

    testWidgets('6. Upcoming approved leave banner displays correctly when no pending exists', (tester) async {
      final leaves = [
        createLeave(
          id: 7,
          type: 'Earned Leave',
          status: 'Approved',
          days: 3,
          from: futureDate1,
          to: futureDate2,
        ),
      ];

      await tester.pumpWidget(buildTestWidget(state: AsyncData(leaves)));
      await tester.pumpAndSettle();

      expect(find.text('Upcoming Approved Leave'), findsOneWidget);
      expect(find.textContaining('Earned Leave'), findsWidgets);
      expect(find.text('Approved'), findsOneWidget);
    });

    testWidgets('7. Pending request takes priority over upcoming approved leave', (tester) async {
      final leaves = [
        createLeave(
          id: 8,
          type: 'Sick Leave',
          status: 'Pending',
          days: 1,
          from: futureDate1,
          to: futureDate1,
        ),
        createLeave(
          id: 9,
          type: 'Earned Leave',
          status: 'Approved',
          days: 4,
          from: futureDate2,
          to: futureDate2,
        ),
      ];

      await tester.pumpWidget(buildTestWidget(state: AsyncData(leaves)));
      await tester.pumpAndSettle();

      expect(find.text('Leave Request Pending'), findsOneWidget);
      expect(find.text('Upcoming Approved Leave'), findsNothing);
    });

    testWidgets('8. Neutral state displays when neither pending nor upcoming approved exists', (tester) async {
      final leaves = [
        createLeave(
          id: 10,
          type: 'Casual Leave',
          status: 'Approved',
          days: 1,
          from: pastDate,
          to: pastDate,
        ),
      ];

      await tester.pumpWidget(buildTestWidget(state: AsyncData(leaves)));
      await tester.pumpAndSettle();

      expect(find.text('No Pending Requests'), findsOneWidget);
      expect(find.text('All leave balances up to date'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
    });

    testWidgets('9. Rejected leave does not reduce balance', (tester) async {
      final leaves = [
        createLeave(
          id: 11,
          type: 'Casual Leave',
          status: 'Rejected',
          days: 5,
          from: pastDate,
          to: pastDate,
        ),
      ];

      await tester.pumpWidget(buildTestWidget(state: AsyncData(leaves)));
      await tester.pumpAndSettle();

      // Casual balance remains 12 / 12
      expect(find.text('12 / 12 days'), findsOneWidget);
    });

    testWidgets('10. Loading state renders skeleton layout', (tester) async {
      await tester.pumpWidget(buildTestWidget(state: const AsyncLoading()));
      await tester.pump();

      expect(find.text('Leave Summary'), findsOneWidget);
      expect(find.text('Apply Leave'), findsOneWidget);
    });

    testWidgets('11. Error state renders error view with retry trigger', (tester) async {
      final notifier = TestEmployeeLeavesNotifier(AsyncError(Exception('API error'), StackTrace.empty));

      await tester.pumpWidget(buildTestWidget(
        state: AsyncError(Exception('API error'), StackTrace.empty),
        notifier: notifier,
      ));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Unable to load leave details'), findsOneWidget);

      await tester.tap(find.byIcon(LucideIcons.refreshCw));
      await tester.pump(const Duration(milliseconds: 100));

      expect(notifier.refreshCalled, isTrue);
    });

    testWidgets('12. Zero approved leaves shows full balance', (tester) async {
      await tester.pumpWidget(buildTestWidget(state: const AsyncData([])));
      await tester.pumpAndSettle();

      expect(find.text('12 / 12 days'), findsOneWidget);
      expect(find.text('8 / 8 days'), findsOneWidget);
      expect(find.text('15 / 15 days'), findsOneWidget);
    });

    testWidgets('13. Remaining balance clamps to zero for excess approved leaves', (tester) async {
      final leaves = [
        createLeave(
          id: 12,
          type: 'Casual Leave',
          status: 'Approved',
          days: 15, // 15 days approved against 12 entitlement
          from: pastDate,
          to: pastDate,
        ),
      ];

      await tester.pumpWidget(buildTestWidget(state: AsyncData(leaves)));
      await tester.pumpAndSettle();

      expect(find.text('0 / 12 days'), findsOneWidget);
    });

    testWidgets('14. Apply Leave header button navigates to /employee/leave', (tester) async {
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
                child: EmployeeLeaveSummaryWidget(),
              ),
            ),
          ),
          GoRoute(
            path: '/employee/leave',
            builder: (context, state) {
              navigatedLocation = state.uri.toString();
              return const Scaffold(body: Text('Apply Leave Screen'));
            },
          ),
        ],
      );

      await tester.pumpWidget(buildTestWidget(
        state: const AsyncData([]),
        router: router,
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Apply Leave'));
      await tester.pumpAndSettle();

      expect(navigatedLocation, '/employee/leave');
    });

    testWidgets('15. Narrow/mobile layout (width 400) renders without overflow', (tester) async {
      final leaves = [
        createLeave(
          id: 13,
          type: 'Casual Leave',
          status: 'Pending',
          days: 2,
          from: futureDate1,
          to: futureDate2,
        ),
      ];

      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(
              body: SizedBox(
                width: 400,
                height: 700,
                child: EmployeeLeaveSummaryWidget(),
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(buildTestWidget(
        state: AsyncData(leaves),
        router: router,
      ));
      await tester.pumpAndSettle();

      expect(find.text('Leave Summary'), findsOneWidget);
      expect(find.text('Leave Request Pending'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
