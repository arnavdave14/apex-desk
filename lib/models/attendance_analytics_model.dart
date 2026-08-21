class MonthlySummaryModel {
  final int attendancePercentage;
  final int lateArrivals;
  final int averageWorkingMinutes;
  final String averageWorkingHours;
  final int overtimeMinutes;
  final String overtimeHours;
  final int presentDays;
  final int absentDays;
  final int leaveDays;
  final int weekoffDays;

  const MonthlySummaryModel({
    required this.attendancePercentage,
    required this.lateArrivals,
    required this.averageWorkingMinutes,
    required this.averageWorkingHours,
    required this.overtimeMinutes,
    required this.overtimeHours,
    required this.presentDays,
    required this.absentDays,
    required this.leaveDays,
    required this.weekoffDays,
  });

  factory MonthlySummaryModel.fromJson(Map<String, dynamic> json) {
    return MonthlySummaryModel(
      attendancePercentage: (json['attendance_percentage'] as num?)?.toInt() ?? 0,
      lateArrivals: (json['late_arrivals'] as num?)?.toInt() ?? 0,
      averageWorkingMinutes: (json['average_working_minutes'] as num?)?.toInt() ?? 0,
      averageWorkingHours: json['average_working_hours']?.toString() ?? '0h 00m',
      overtimeMinutes: (json['overtime_minutes'] as num?)?.toInt() ?? 0,
      overtimeHours: json['overtime_hours']?.toString() ?? '0h 00m',
      presentDays: (json['present_days'] as num?)?.toInt() ?? 0,
      absentDays: (json['absent_days'] as num?)?.toInt() ?? 0,
      leaveDays: (json['leave_days'] as num?)?.toInt() ?? 0,
      weekoffDays: (json['weekoff_days'] as num?)?.toInt() ?? 0,
    );
  }

  factory MonthlySummaryModel.empty() {
    return const MonthlySummaryModel(
      attendancePercentage: 0,
      lateArrivals: 0,
      averageWorkingMinutes: 0,
      averageWorkingHours: '0h 00m',
      overtimeMinutes: 0,
      overtimeHours: '0h 00m',
      presentDays: 0,
      absentDays: 0,
      leaveDays: 0,
      weekoffDays: 0,
    );
  }
}

class WeeklySummaryItemModel {
  final int week;
  final String label;
  final String startDate;
  final String endDate;
  final int attendancePercentage;
  final int lateArrivals;
  final int averageWorkingMinutes;
  final String averageWorkingHours;
  final int overtimeMinutes;
  final String overtimeHours;
  final int presentDays;
  final int absentDays;

  const WeeklySummaryItemModel({
    required this.week,
    required this.label,
    required this.startDate,
    required this.endDate,
    required this.attendancePercentage,
    required this.lateArrivals,
    required this.averageWorkingMinutes,
    required this.averageWorkingHours,
    required this.overtimeMinutes,
    required this.overtimeHours,
    required this.presentDays,
    required this.absentDays,
  });

  factory WeeklySummaryItemModel.fromJson(Map<String, dynamic> json) {
    return WeeklySummaryItemModel(
      week: (json['week'] as num?)?.toInt() ?? 1,
      label: json['label']?.toString() ?? 'Week 1',
      startDate: json['start_date']?.toString() ?? '',
      endDate: json['end_date']?.toString() ?? '',
      attendancePercentage: (json['attendance_percentage'] as num?)?.toInt() ?? 0,
      lateArrivals: (json['late_arrivals'] as num?)?.toInt() ?? 0,
      averageWorkingMinutes: (json['average_working_minutes'] as num?)?.toInt() ?? 0,
      averageWorkingHours: json['average_working_hours']?.toString() ?? '0h 00m',
      overtimeMinutes: (json['overtime_minutes'] as num?)?.toInt() ?? 0,
      overtimeHours: json['overtime_hours']?.toString() ?? '0h 00m',
      presentDays: (json['present_days'] as num?)?.toInt() ?? 0,
      absentDays: (json['absent_days'] as num?)?.toInt() ?? 0,
    );
  }
}

class DailyGraphItemModel {
  final String date;
  final String day;
  final String status;
  final int workingMinutes;
  final String workingHours;
  final int overtimeMinutes;
  final int lateMinutes;
  final String checkIn;
  final String checkOut;

  const DailyGraphItemModel({
    required this.date,
    required this.day,
    required this.status,
    required this.workingMinutes,
    required this.workingHours,
    required this.overtimeMinutes,
    required this.lateMinutes,
    required this.checkIn,
    required this.checkOut,
  });

  factory DailyGraphItemModel.fromJson(Map<String, dynamic> json) {
    return DailyGraphItemModel(
      date: json['date']?.toString() ?? '',
      day: json['day']?.toString() ?? '',
      status: json['status']?.toString() ?? 'absent',
      workingMinutes: (json['working_minutes'] as num?)?.toInt() ?? 0,
      workingHours: json['working_hours']?.toString() ?? '0h 00m',
      overtimeMinutes: (json['overtime_minutes'] as num?)?.toInt() ?? 0,
      lateMinutes: (json['late_minutes'] as num?)?.toInt() ?? 0,
      checkIn: json['check_in']?.toString() ?? '--:--',
      checkOut: json['check_out']?.toString() ?? '--:--',
    );
  }
}

class EmployeeAttendanceAnalyticsModel {
  final bool success;
  final String employeeId;
  final String employeeName;
  final String month;
  final MonthlySummaryModel monthlySummary;
  final List<WeeklySummaryItemModel> weeklySummary;
  final List<DailyGraphItemModel> dailyGraph;

  const EmployeeAttendanceAnalyticsModel({
    required this.success,
    required this.employeeId,
    required this.employeeName,
    required this.month,
    required this.monthlySummary,
    required this.weeklySummary,
    required this.dailyGraph,
  });

  factory EmployeeAttendanceAnalyticsModel.fromJson(Map<String, dynamic> json) {
    return EmployeeAttendanceAnalyticsModel(
      success: json['success'] == true,
      employeeId: json['employee_id']?.toString() ?? '',
      employeeName: json['employee_name']?.toString() ?? '',
      month: json['month']?.toString() ?? '',
      monthlySummary: json['monthly_summary'] != null
          ? MonthlySummaryModel.fromJson(json['monthly_summary'] as Map<String, dynamic>)
          : MonthlySummaryModel.empty(),
      weeklySummary: (json['weekly_summary'] as List<dynamic>?)
              ?.map((e) => WeeklySummaryItemModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      dailyGraph: (json['daily_graph'] as List<dynamic>?)
              ?.map((e) => DailyGraphItemModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  factory EmployeeAttendanceAnalyticsModel.empty({String employeeId = '', String month = ''}) {
    return EmployeeAttendanceAnalyticsModel(
      success: true,
      employeeId: employeeId,
      employeeName: '',
      month: month,
      monthlySummary: MonthlySummaryModel.empty(),
      weeklySummary: [],
      dailyGraph: [],
    );
  }
}
