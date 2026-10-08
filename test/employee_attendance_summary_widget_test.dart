import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:project_office/models/attendance_model.dart';
import 'package:project_office/providers/attendance_provider.dart';
import 'package:project_office/widgets/employee/employee_attendance_summary_widget.dart';

class MockAttendanceNotifier extends AttendanceNotifier {
  final AttendanceState initialState;
  bool clockInCalled = false;
  bool startBreakCalled = false;
  bool endBreakCalled = false;
  bool clockOutCalled = false;

  MockAttendanceNotifier(this.initialState);

  @override
  AttendanceState build() {
    return initialState;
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
  AttendanceDashboardData createDashboardData({
    String start = '09:00',
    String end = '18:00',
    bool isHoliday = false,
    bool isWeekoff = false,
    String? holidayName,
    int overtimeMinutes = 0,
  }) {
    return AttendanceDashboardData(
      employeeId: 'EMP-001',
      employeeName: 'John Doe',
      selectedMonth: '2026-09',
      officeSettings: OfficeSettingsDataModel(
        workDayStart: start,
        workDayEnd: end,
        lateGraceMinutes: 15,
        halfDayMinimumHours: 4.5,
        weeklyOffDays: 'Sunday',
        overtimeEnabled: true,
        weekoffOvertimeEnabled: true,
        timezone: 'Asia/Kolkata',
      ),
      todayState: TodayAttendanceStateModel(
        isClockedIn: false,
        isClockedOut: false,
        isOnBreak: false,
        status: 'NOT_STARTED',
        todayDate: '2026-09-11',
        workingDurationStr: '00h 00m 00s',
        workingDurationSeconds: 0,
        workingMinutes: 0,
        lateMinutes: 0,
        overtimeMinutes: overtimeMinutes,
        scheduledStart: start,
        scheduledEnd: end,
        isWeekoff: isWeekoff,
        isHoliday: isHoliday,
        holidayName: holidayName,
      ),
      monthlySummary: MonthlySummaryStatsModel(
        selectedMonth: '2026-09',
        daysInMonth: 30,
        scheduledWorkingDays: 22,
        effectiveWorkingDays: 20,
        presentCount: 20,
        absentCount: 2,
        lateCount: 0,
        leaveCount: 0,
        overtimeCount: 0,
        overtimeDurationMins: overtimeMinutes,
        overtimeDurationStr: '00h 00m',
        attendancePercentage: 90.0,
        avgWorkingHoursMins: 480,
        avgWorkingHoursStr: '08h 00m',
      ),
      calendarDays: [],
      weeklyAnalytics: WeeklyAnalyticsModel(
        weekLabel: 'Week 37',
        days: [],
        totalWorkingHours: '40h',
        totalOvertimeHours: '0h',
        lateArrivals: 0,
        attendancePercentage: 90.0,
      ),
      dailyGraph: [],
    );
  }

  Widget createTestWidget({
    required AttendanceState attendanceState,
    MockAttendanceNotifier? mockNotifier,
    double width = 800,
    double height = 600,
  }) {
    final notifier = mockNotifier ?? MockAttendanceNotifier(attendanceState);
    return ProviderScope(
      overrides: [
        attendanceProvider.overrideWith(() => notifier),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              height: height,
              child: const SingleChildScrollView(
                child: EmployeeAttendanceSummaryWidget(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  group('EmployeeAttendanceSummaryWidget Unit & Visual Tests', () {
    testWidgets('1. NOT STARTED renders correctly', (tester) async {
      final state = AttendanceState(
        isLoading: false,
        clockInTime: null,
        clockOutTime: null,
        isOnBreak: false,
        dashboardData: createDashboardData(),
      );

      await tester.pumpWidget(createTestWidget(attendanceState: state));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Live Work Session'), findsOneWidget);
      expect(find.text('NOT STARTED'), findsOneWidget);
      expect(find.text('Clock In Now'), findsOneWidget);
      expect(find.text('Not clocked in yet today'), findsOneWidget);
    });

    testWidgets('2. WORKING renders correctly', (tester) async {
      final clockIn = DateTime.now().subtract(const Duration(hours: 3));
      final state = AttendanceState(
        isLoading: false,
        clockInTime: clockIn,
        clockOutTime: null,
        isOnBreak: false,
        dashboardData: createDashboardData(),
      );

      await tester.pumpWidget(createTestWidget(attendanceState: state));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('WORKING'), findsOneWidget);
      expect(find.text('Take Break'), findsOneWidget);
      expect(find.text('Clock Out'), findsOneWidget);
    });

    testWidgets('3. ON BREAK renders correctly', (tester) async {
      final clockIn = DateTime.now().subtract(const Duration(hours: 4));
      final state = AttendanceState(
        isLoading: false,
        clockInTime: clockIn,
        clockOutTime: null,
        isOnBreak: true,
        totalBreakDuration: const Duration(minutes: 30),
        dashboardData: createDashboardData(),
      );

      await tester.pumpWidget(createTestWidget(attendanceState: state));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('ON BREAK'), findsOneWidget);
      expect(find.text('Resume Work'), findsOneWidget);
      expect(find.text('30 mins'), findsOneWidget);
    });

    testWidgets('4. CLOCKED OUT renders correctly', (tester) async {
      final clockIn = DateTime.now().subtract(const Duration(hours: 9));
      final clockOut = DateTime.now();
      final state = AttendanceState(
        isLoading: false,
        clockInTime: clockIn,
        clockOutTime: clockOut,
        isOnBreak: false,
        dashboardData: createDashboardData(),
      );

      await tester.pumpWidget(createTestWidget(attendanceState: state));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('CLOCKED OUT'), findsOneWidget);
      expect(find.textContaining('Shift Completed'), findsOneWidget);
    });

    testWidgets('5. Dynamic shift target calculation (10:00 - 19:00)', (tester) async {
      final state = AttendanceState(
        isLoading: false,
        dashboardData: createDashboardData(start: '10:00', end: '19:00'),
      );

      await tester.pumpWidget(createTestWidget(attendanceState: state));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Schedule: 10:00 – 19:00'), findsOneWidget);
      expect(find.text("10:00 – 19:00"), findsOneWidget);
    });

    testWidgets('6. Missing/invalid shift target handled gracefully', (tester) async {
      final state = AttendanceState(
        isLoading: false,
        dashboardData: createDashboardData(start: '', end: ''),
      );

      await tester.pumpWidget(createTestWidget(attendanceState: state));
      await tester.pump(const Duration(milliseconds: 100));

      // Falls back to 09:00 - 18:00 defaults without exception
      expect(find.text('Live Work Session'), findsOneWidget);
    });

    testWidgets('7. Progress clamps correctly for overtime', (tester) async {
      final clockIn = DateTime.now().subtract(const Duration(hours: 12));
      final state = AttendanceState(
        isLoading: false,
        clockInTime: clockIn,
        clockOutTime: null,
        isOnBreak: false,
        dashboardData: createDashboardData(overtimeMinutes: 180),
      );

      await tester.pumpWidget(createTestWidget(attendanceState: state));
      await tester.pump(const Duration(milliseconds: 100));

      final progressFinder = find.byType(LinearProgressIndicator);
      expect(progressFinder, findsOneWidget);
      final progressWidget = tester.widget<LinearProgressIndicator>(progressFinder);
      expect(progressWidget.value, lessThanOrEqualTo(1.0));
      expect(progressWidget.value, greaterThanOrEqualTo(0.0));
    });

    testWidgets('8. Zero/missing attendance data does not crash', (tester) async {
      final state = AttendanceState(
        isLoading: false,
        clockInTime: null,
        clockOutTime: null,
        dashboardData: null,
      );

      await tester.pumpWidget(createTestWidget(attendanceState: state));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('NOT STARTED'), findsOneWidget);
      expect(find.text('Clock In Now'), findsOneWidget);
    });

    testWidgets('9. Holiday/weekoff state renders banner', (tester) async {
      final state = AttendanceState(
        isLoading: false,
        dashboardData: createDashboardData(isHoliday: true, holidayName: 'Diwali'),
      );

      await tester.pumpWidget(createTestWidget(attendanceState: state));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('DIWALI'), findsOneWidget);
      expect(find.textContaining('Scheduled Non-Working Day • Diwali'), findsOneWidget);
      expect(find.text('Clock In Now'), findsNothing);
    });

    testWidgets('10. Responsive summary does not overflow on mobile (width 400)', (tester) async {
      final state = AttendanceState(
        isLoading: false,
        dashboardData: createDashboardData(),
      );

      await tester.pumpWidget(createTestWidget(
        attendanceState: state,
        width: 400,
        height: 700,
      ));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Worked Today'), findsOneWidget);
      expect(find.text('Break Duration'), findsOneWidget);
      expect(find.text("Today's Shift"), findsOneWidget);
      expect(find.text('Overtime'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('11a. Clock In callback invokes clockIn notifier method', (tester) async {
      final notStartedState = AttendanceState(
        isLoading: false,
        dashboardData: createDashboardData(),
      );
      final notifier = MockAttendanceNotifier(notStartedState);

      await tester.pumpWidget(createTestWidget(
        attendanceState: notStartedState,
        mockNotifier: notifier,
      ));
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.text('Clock In Now'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(notifier.clockInCalled, isTrue);
    });

    testWidgets('11b. Take Break & Clock Out callbacks invoke notifier methods', (tester) async {
      final workingState = AttendanceState(
        isLoading: false,
        clockInTime: DateTime.now().subtract(const Duration(hours: 2)),
        dashboardData: createDashboardData(),
      );
      final notifier = MockAttendanceNotifier(workingState);

      await tester.pumpWidget(createTestWidget(
        attendanceState: workingState,
        mockNotifier: notifier,
      ));
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.text('Take Break'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(notifier.startBreakCalled, isTrue);

      await tester.tap(find.text('Clock Out'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(notifier.clockOutCalled, isTrue);
    });

    testWidgets('11c. Resume Work callback invokes endBreak notifier method', (tester) async {
      final onBreakState = AttendanceState(
        isLoading: false,
        clockInTime: DateTime.now().subtract(const Duration(hours: 3)),
        isOnBreak: true,
        dashboardData: createDashboardData(),
      );
      final notifier = MockAttendanceNotifier(onBreakState);

      await tester.pumpWidget(createTestWidget(
        attendanceState: onBreakState,
        mockNotifier: notifier,
      ));
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.text('Resume Work'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(notifier.endBreakCalled, isTrue);
    });
  });
}
