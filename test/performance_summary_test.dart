import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:project_office/models/attendance_model.dart';
import 'package:project_office/models/project_model.dart';
import 'package:project_office/models/today_task_model.dart';
import 'package:project_office/providers/attendance_provider.dart';
import 'package:project_office/providers/projects_provider.dart';
import 'package:project_office/providers/today_tasks_provider.dart';
import 'package:project_office/widgets/employee/employee_performance_summary_widget.dart';

class TestTodayTasksNotifier extends TodayTasksNotifier {
  TestTodayTasksNotifier(super.ref, List<TodayTask> initial) {
    state = initial;
  }

  @override
  Future<void> changeDate(DateTime newDate, {bool forceRefresh = false}) async {}
}

class TestAttendanceNotifier extends AttendanceNotifier {
  final AttendanceState initialState;
  TestAttendanceNotifier(this.initialState);

  @override
  AttendanceState build() {
    return initialState;
  }
}

void main() {
  final sampleToday = DateTime.now();

  final List<TodayTask> sampleTasks = [
    TodayTask(
      id: 1,
      title: 'Task 1',
      priority: 'High',
      status: 'Completed',
      taskDate: sampleToday,
      createdAt: sampleToday,
      updatedAt: sampleToday,
    ),
    TodayTask(
      id: 2,
      title: 'Task 2',
      priority: 'Medium',
      status: 'Pending',
      taskDate: sampleToday,
      createdAt: sampleToday,
      updatedAt: sampleToday,
    ),
  ];

  final List<ProjectModel> sampleProjects = [
    ProjectModel(
      id: '101',
      projectName: 'Project Alpha',
      clientName: 'Acme Corp',
      companyName: 'ApexDesk',
      manager: 'Rahul Sharma',
      budget: 50000,
      startDate: sampleToday,
      deadline: sampleToday.add(const Duration(days: 30)),
      status: 'In Progress',
      description: 'Alpha project details',
      createdAt: sampleToday,
    ),
  ];

  final sampleAttendanceDashboard = AttendanceDashboardData(
    employeeId: 'emp01',
    employeeName: 'Rahul Sharma',
    selectedMonth: '2026-09',
    officeSettings: OfficeSettingsDataModel(
      workDayStart: '09:00',
      workDayEnd: '18:00',
      lateGraceMinutes: 15,
      halfDayMinimumHours: 4.0,
      weeklyOffDays: 'Sunday',
      overtimeEnabled: true,
      weekoffOvertimeEnabled: true,
      timezone: 'Asia/Kolkata',
    ),
    todayState: TodayAttendanceStateModel(
      isClockedIn: true,
      isClockedOut: false,
      isOnBreak: false,
      status: 'CLOCKED_IN',
      todayDate: '2026-09-11',
      workingDurationStr: '04h 30m',
      workingDurationSeconds: 16200,
      workingMinutes: 270,
      lateMinutes: 0,
      overtimeMinutes: 0,
      scheduledStart: '09:00',
      scheduledEnd: '18:00',
      isWeekoff: false,
      isHoliday: false,
    ),
    monthlySummary: MonthlySummaryStatsModel(
      selectedMonth: '2026-09',
      daysInMonth: 30,
      scheduledWorkingDays: 22,
      effectiveWorkingDays: 20,
      presentCount: 18,
      absentCount: 2,
      lateCount: 1,
      leaveCount: 0,
      overtimeCount: 0,
      overtimeDurationMins: 0,
      overtimeDurationStr: '0h 00m',
      attendancePercentage: 90.0,
      avgWorkingHoursMins: 495,
      avgWorkingHoursStr: '8h 15m',
    ),
    calendarDays: [],
    weeklyAnalytics: WeeklyAnalyticsModel(
      weekLabel: 'Week 2',
      days: [
        WeeklyDayDataModel(
          dayName: 'Mon',
          date: '2026-09-07',
          dayNum: 7,
          workingHours: 8.0,
          workingMinutes: 480,
          overtimeMinutes: 0,
          status: 'present',
          isWeekoff: false,
        ),
      ],
      totalWorkingHours: '40h',
      totalOvertimeHours: '0h',
      lateArrivals: 0,
      attendancePercentage: 100.0,
    ),
    dailyGraph: [],
  );

  Widget buildWidget({
    AttendanceState? attendanceState,
    List<TodayTask>? tasks,
    List<ProjectModel>? projects,
  }) {
    final attState = attendanceState ??
        AttendanceState(
          isLoading: false,
          dashboardData: sampleAttendanceDashboard,
        );
    final taskList = tasks ?? sampleTasks;
    final projectList = projects ?? sampleProjects;

    return ProviderScope(
      overrides: [
        attendanceProvider.overrideWith(() => TestAttendanceNotifier(attState)),
        todayTasksProvider.overrideWith((ref) => TestTodayTasksNotifier(ref, taskList)),
        employeeProjectsProvider.overrideWithValue(projectList),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: EmployeePerformanceSummaryWidget(),
          ),
        ),
      ),
    );
  }

  group('Performance Summary Dynamic Data & Edge Case Tests', () {
    testWidgets('1. Real attendance value renders (90%)', (tester) async {
      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.text('Monthly Attendance'), findsOneWidget);
      expect(find.text('90%'), findsOneWidget);
    });

    testWidgets('2. Task completion calculation renders (1/2 50%)', (tester) async {
      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.text('Today Task Completion'), findsOneWidget);
      expect(find.text('1/2 (50%)'), findsOneWidget);
    });

    testWidgets('3. Active project count renders (1 Active)', (tester) async {
      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.text('Active Projects'), findsOneWidget);
      expect(find.text('1 Active'), findsOneWidget);
    });

    testWidgets('4. Average working hours renders (8h 15m)', (tester) async {
      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.text('Avg. Daily Hours'), findsOneWidget);
      expect(find.text('8h 15m'), findsOneWidget);
    });

    testWidgets('5. Overall score calculation ((90 + 50) / 2 = 70%)', (tester) async {
      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.text('70%'), findsOneWidget);
      expect(find.text('Average'), findsOneWidget);
    });

    testWidgets('6. Handles zero attendance data gracefully', (tester) async {
      await tester.pumpWidget(buildWidget(
        attendanceState: AttendanceState(
          isLoading: false,
          dashboardData: null,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Monthly Attendance'), findsOneWidget);
      expect(find.text('N/A'), findsWidgets);
    });

    testWidgets('7. Handles zero tasks gracefully', (tester) async {
      await tester.pumpWidget(buildWidget(tasks: []));
      await tester.pumpAndSettle();

      expect(find.text('Today Task Completion'), findsOneWidget);
      expect(find.text('No tasks'), findsOneWidget);
    });

    testWidgets('8. Handles zero projects gracefully', (tester) async {
      await tester.pumpWidget(buildWidget(projects: []));
      await tester.pumpAndSettle();

      expect(find.text('Active Projects'), findsOneWidget);
      expect(find.text('0 Active'), findsOneWidget);
    });

    testWidgets('9. Handles loading state cleanly', (tester) async {
      await tester.pumpWidget(buildWidget(
        attendanceState: AttendanceState(
          isLoading: true,
          dashboardData: null,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Loading...'), findsOneWidget);
    });

    testWidgets('10. Verified zero hardcoded mock values remain (94%, 98%, 92%, 95%, 4.9/5, 8h 20m)', (tester) async {
      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.text('94%'), findsNothing);
      expect(find.text('98%'), findsNothing);
      expect(find.text('92%'), findsNothing);
      expect(find.text('95%'), findsNothing);
      expect(find.text('4.9 / 5'), findsNothing);
      expect(find.text('8h 20m'), findsNothing);
    });
  });
}
