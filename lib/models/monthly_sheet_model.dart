class MonthlyDayAttendanceItem {
  final String status; // 'P', 'A', 'HD', 'L', 'LT', 'H', 'O', '--'
  final String clockIn;
  final String clockOut;
  final String workingHours;
  final int workingMinutes;
  final int lateMinutes;
  final int overtimeMinutes;
  final bool isWfh;
  final bool isRegularized;
  final String note;

  const MonthlyDayAttendanceItem({
    required this.status,
    this.clockIn = '--',
    this.clockOut = '--',
    this.workingHours = '--',
    this.workingMinutes = 0,
    this.lateMinutes = 0,
    this.overtimeMinutes = 0,
    this.isWfh = false,
    this.isRegularized = false,
    this.note = '',
  });

  factory MonthlyDayAttendanceItem.fromJson(Map<String, dynamic> json) {
    return MonthlyDayAttendanceItem(
      status: json['status'] as String? ?? '--',
      clockIn: json['clock_in'] as String? ?? '--',
      clockOut: json['clock_out'] as String? ?? '--',
      workingHours: json['working_hours'] as String? ?? '--',
      workingMinutes: (json['working_minutes'] as num?)?.toInt() ?? 0,
      lateMinutes: (json['late_minutes'] as num?)?.toInt() ?? 0,
      overtimeMinutes: (json['overtime_minutes'] as num?)?.toInt() ?? 0,
      isWfh: json['is_wfh'] == true,
      isRegularized: json['is_regularized'] == true,
      note: json['note'] as String? ?? '',
    );
  }
}

class MonthlySheetEmployee {
  final String employeeId;
  final int userId;
  final String name;
  final String department;
  final String? joiningDate;
  final Map<String, MonthlyDayAttendanceItem> days;
  final double totalPresent;
  final int totalAbsent;
  final int totalLate;
  final int totalLeave;
  final int totalHalfDay;
  final int totalOvertime;
  final int totalWorkingDays;
  final int attendancePercentage;

  const MonthlySheetEmployee({
    required this.employeeId,
    required this.userId,
    required this.name,
    required this.department,
    this.joiningDate,
    required this.days,
    required this.totalPresent,
    required this.totalAbsent,
    required this.totalLate,
    required this.totalLeave,
    required this.totalHalfDay,
    required this.totalOvertime,
    required this.totalWorkingDays,
    required this.attendancePercentage,
  });

  factory MonthlySheetEmployee.fromJson(Map<String, dynamic> json) {
    final daysMap = <String, MonthlyDayAttendanceItem>{};
    if (json['days'] is Map) {
      (json['days'] as Map).forEach((k, v) {
        if (v is Map<String, dynamic>) {
          daysMap[k.toString()] = MonthlyDayAttendanceItem.fromJson(v);
        } else if (v is Map) {
          daysMap[k.toString()] =
              MonthlyDayAttendanceItem.fromJson(Map<String, dynamic>.from(v));
        }
      });
    }

    return MonthlySheetEmployee(
      employeeId: json['employee_id'] as String? ?? '',
      userId: (json['user_id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      department: json['department'] as String? ?? 'General',
      joiningDate: json['joining_date'] as String?,
      days: daysMap,
      totalPresent: (json['total_present'] as num?)?.toDouble() ?? 0.0,
      totalAbsent: (json['total_absent'] as num?)?.toInt() ?? 0,
      totalLate: (json['total_late'] as num?)?.toInt() ?? 0,
      totalLeave: (json['total_leave'] as num?)?.toInt() ?? 0,
      totalHalfDay: (json['total_half_day'] as num?)?.toInt() ?? 0,
      totalOvertime: (json['total_overtime'] as num?)?.toInt() ?? 0,
      totalWorkingDays: (json['total_working_days'] as num?)?.toInt() ?? 0,
      attendancePercentage:
          (json['attendance_percentage'] as num?)?.toInt() ?? 0,
    );
  }
}

class MonthlySheetSummary {
  final double totalPresent;
  final int totalAbsent;
  final int totalLeave;
  final int totalLate;
  final int totalHalfDay;
  final int totalOvertime;

  const MonthlySheetSummary({
    this.totalPresent = 0.0,
    this.totalAbsent = 0,
    this.totalLeave = 0,
    this.totalLate = 0,
    this.totalHalfDay = 0,
    this.totalOvertime = 0,
  });

  factory MonthlySheetSummary.fromJson(Map<String, dynamic> json) {
    return MonthlySheetSummary(
      totalPresent: (json['total_present'] as num?)?.toDouble() ?? 0.0,
      totalAbsent: (json['total_absent'] as num?)?.toInt() ?? 0,
      totalLeave: (json['total_leave'] as num?)?.toInt() ?? 0,
      totalLate: (json['total_late'] as num?)?.toInt() ?? 0,
      totalHalfDay: (json['total_half_day'] as num?)?.toInt() ?? 0,
      totalOvertime: (json['total_overtime'] as num?)?.toInt() ?? 0,
    );
  }
}

class MonthlySheetResponse {
  final bool success;
  final String month;
  final int daysInMonth;
  final int? todayDay;
  final String shiftStart;
  final String shiftEnd;
  final int graceMinutes;
  final List<String> weeklyOffs;
  final List<int> holidayDays;
  final MonthlySheetSummary summary;
  final List<MonthlySheetEmployee> employees;

  const MonthlySheetResponse({
    this.success = true,
    required this.month,
    required this.daysInMonth,
    this.todayDay,
    this.shiftStart = '09:00',
    this.shiftEnd = '18:00',
    this.graceMinutes = 15,
    this.weeklyOffs = const [],
    this.holidayDays = const [],
    required this.summary,
    required this.employees,
  });

  factory MonthlySheetResponse.fromJson(Map<String, dynamic> json) {
    return MonthlySheetResponse(
      success: json['success'] == true,
      month: json['month'] as String? ?? '',
      daysInMonth: (json['days_in_month'] as num?)?.toInt() ?? 30,
      todayDay: (json['today_day'] as num?)?.toInt(),
      shiftStart: json['shift_start'] as String? ?? '09:00',
      shiftEnd: json['shift_end'] as String? ?? '18:00',
      graceMinutes: (json['grace_minutes'] as num?)?.toInt() ?? 15,
      weeklyOffs: (json['weekly_offs'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      holidayDays: (json['holiday_days'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      summary: json['summary'] != null
          ? MonthlySheetSummary.fromJson(
              Map<String, dynamic>.from(json['summary']))
          : const MonthlySheetSummary(),
      employees: (json['employees'] as List<dynamic>?)
              ?.map((e) =>
                  MonthlySheetEmployee.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          const [],
    );
  }
}
