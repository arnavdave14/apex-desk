import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:project_office/providers/attendance_provider.dart';
import 'package:project_office/widgets/employee/employee_work_status_bar.dart';

class TestAttendanceNotifier extends AttendanceNotifier {
  final AttendanceState _initialState;
  bool clockInCalled = false;
  bool clockOutCalled = false;
  bool startBreakCalled = false;
  bool endBreakCalled = false;

  TestAttendanceNotifier(this._initialState);

  @override
  AttendanceState build() {
    return _initialState;
  }

  @override
  Future<String?> clockIn([String workMode = 'OFFICE']) async {
    clockInCalled = true;
    return null;
  }

  @override
  Future<String?> clockOut([String? workSummary]) async {
    clockOutCalled = true;
    return null;
  }

  @override
  Future<String?> startBreak([String breakType = 'GENERAL']) async {
    startBreakCalled = true;
    return null;
  }

  @override
  Future<String?> endBreak() async {
    endBreakCalled = true;
    return null;
  }
}

void main() {
  Widget buildTestWidget({
    required AttendanceState state,
    TestAttendanceNotifier? notifier,
    double width = 900,
    double height = 600,
  }) {
    final testNotifier = notifier ?? TestAttendanceNotifier(state);

    return ProviderScope(
      overrides: [
        attendanceProvider.overrideWith(() => testNotifier),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              height: height,
              child: const EmployeeWorkStatusBar(),
            ),
          ),
        ),
      ),
    );
  }

  group('EmployeeWorkStatusBar Unit & Visual Tests', () {
    testWidgets('1. NOT STARTED renders correct state badge', (tester) async {
      final state = AttendanceState(
        clockInTime: null,
        clockOutTime: null,
        isOnBreak: false,
        isLoading: false,
      );

      await tester.pumpWidget(buildTestWidget(state: state));
      await tester.pump();

      expect(find.text('NOT STARTED'), findsOneWidget);
      expect(find.text('Clock In'), findsOneWidget);
    });

    testWidgets('2. WORKING renders correct state badge', (tester) async {
      final state = AttendanceState(
        clockInTime: DateTime.now().subtract(const Duration(hours: 2)),
        clockOutTime: null,
        isOnBreak: false,
        isLoading: false,
      );

      await tester.pumpWidget(buildTestWidget(state: state));
      await tester.pump();

      expect(find.text('WORKING'), findsOneWidget);
      expect(find.text('Take Break'), findsOneWidget);
    });

    testWidgets('3. ON BREAK renders correct state badge', (tester) async {
      final state = AttendanceState(
        clockInTime: DateTime.now().subtract(const Duration(hours: 3)),
        clockOutTime: null,
        isOnBreak: true,
        breakStartTime: DateTime.now().subtract(const Duration(minutes: 15)),
        isLoading: false,
      );

      await tester.pumpWidget(buildTestWidget(state: state));
      await tester.pump();

      expect(find.text('ON BREAK'), findsOneWidget);
      expect(find.text('Resume Work'), findsOneWidget);
    });

    testWidgets('4. CLOCKED OUT renders correct state badge', (tester) async {
      final state = AttendanceState(
        clockInTime: DateTime.now().subtract(const Duration(hours: 8)),
        clockOutTime: DateTime.now().subtract(const Duration(minutes: 10)),
        isOnBreak: false,
        isLoading: false,
      );

      await tester.pumpWidget(buildTestWidget(state: state));
      await tester.pump();

      expect(find.text('CLOCKED OUT'), findsOneWidget);
      expect(find.text('Shift Completed'), findsOneWidget);
    });

    testWidgets('5. Clock In action invokes existing provider method', (tester) async {
      final state = AttendanceState(
        clockInTime: null,
        clockOutTime: null,
        isOnBreak: false,
        isLoading: false,
      );
      final notifier = TestAttendanceNotifier(state);

      await tester.pumpWidget(buildTestWidget(state: state, notifier: notifier));
      await tester.pump();

      await tester.tap(find.text('Clock In'));
      await tester.pump();

      expect(notifier.clockInCalled, isTrue);
    });

    testWidgets('6. Take Break action invokes startBreak', (tester) async {
      final state = AttendanceState(
        clockInTime: DateTime.now().subtract(const Duration(hours: 2)),
        clockOutTime: null,
        isOnBreak: false,
        isLoading: false,
      );
      final notifier = TestAttendanceNotifier(state);

      await tester.pumpWidget(buildTestWidget(state: state, notifier: notifier));
      await tester.pump();

      await tester.tap(find.text('Take Break'));
      await tester.pump();

      expect(notifier.startBreakCalled, isTrue);
    });

    testWidgets('7. Resume Work action invokes endBreak', (tester) async {
      final state = AttendanceState(
        clockInTime: DateTime.now().subtract(const Duration(hours: 3)),
        clockOutTime: null,
        isOnBreak: true,
        breakStartTime: DateTime.now().subtract(const Duration(minutes: 15)),
        isLoading: false,
      );
      final notifier = TestAttendanceNotifier(state);

      await tester.pumpWidget(buildTestWidget(state: state, notifier: notifier));
      await tester.pump();

      await tester.tap(find.text('Resume Work'));
      await tester.pump();

      expect(notifier.endBreakCalled, isTrue);
    });

    testWidgets('8. Existing mock values are gone', (tester) async {
      final state = AttendanceState(
        clockInTime: null,
        clockOutTime: null,
        isOnBreak: false,
        isLoading: false,
      );

      await tester.pumpWidget(buildTestWidget(state: state));
      await tester.pump();

      expect(find.text('14 Days Left'), findsNothing);
      expect(find.text('Pending Tasks'), findsNothing);
      expect(find.text('Running Projects'), findsNothing);
      expect(find.text('Leave Balance'), findsNothing);
    });

    testWidgets('9. Responsive narrow layout (width 380) renders without overflow', (tester) async {
      final state = AttendanceState(
        clockInTime: DateTime.now().subtract(const Duration(hours: 4)),
        clockOutTime: null,
        isOnBreak: false,
        isLoading: false,
      );

      await tester.pumpWidget(
        buildTestWidget(state: state, width: 380, height: 400),
      );
      await tester.pumpAndSettle();

      expect(find.text('WORKING'), findsOneWidget);
      expect(find.text('Take Break'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('10. Duplicate metrics are no longer rendered', (tester) async {
      final state = AttendanceState(
        clockInTime: DateTime.now().subtract(const Duration(hours: 4)),
        clockOutTime: null,
        isOnBreak: false,
        isLoading: false,
      );

      await tester.pumpWidget(buildTestWidget(state: state));
      await tester.pump();

      expect(find.text('Working Hours (Live)'), findsNothing);
      expect(find.text('Pending Tasks'), findsNothing);
      expect(find.text('Running Projects'), findsNothing);
      expect(find.text('Leave Balance'), findsNothing);
    });

    testWidgets('11. Timer does not run after clock-out', (tester) async {
      final state = AttendanceState(
        clockInTime: DateTime.now().subtract(const Duration(hours: 8)),
        clockOutTime: DateTime.now().subtract(const Duration(minutes: 30)),
        isOnBreak: false,
        isLoading: false,
      );

      await tester.pumpWidget(buildTestWidget(state: state));
      await tester.pump();

      // Advancing time should not cause errors or unexpected ticks
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('CLOCKED OUT'), findsOneWidget);
    });

    testWidgets('12. Loading state prevents duplicate action', (tester) async {
      final state = AttendanceState(
        clockInTime: null,
        clockOutTime: null,
        isOnBreak: false,
        isLoading: true, // Action/State is loading
      );
      final notifier = TestAttendanceNotifier(state);

      await tester.pumpWidget(buildTestWidget(state: state, notifier: notifier));
      await tester.pump();

      final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(button.onPressed, isNull); // Disabled when loading
    });
  });
}
