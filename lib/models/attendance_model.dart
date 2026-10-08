
class AttendanceRecord {
  final String id;
  final String userId;
  final DateTime date;
  final DateTime? clockInTime;
  final DateTime? clockOutTime;
  final String status; // 'On Time','Late','Absent','Half Day'
  final Duration workingHours;
  final int lateMinutes;
  final int overtimeMinutes;
  final Duration breakDuration;
  final DateTime? createdAt;
  final List<BreakRecord> breaks;

  AttendanceRecord({
    required this.id,
    required this.userId,
    required this.date,
    this.clockInTime,
    this.clockOutTime,
    required this.status,
    required this.workingHours,
    this.lateMinutes = 0,
    this.overtimeMinutes = 0,
    this.breakDuration = Duration.zero,
    this.createdAt,
    this.breaks = const [],
  });

  static DateTime? _parseDate(dynamic val) {
    if (val == null) return null;
    if (val is DateTime) return val;
    if (val is String) return DateTime.tryParse(val);
    return null;
  }

  factory AttendanceRecord.fromMap(Map<String, dynamic> map, String id) {
    final clockIn =
        _parseDate(map['clockInTime']) ?? _parseDate(map['checkIn']);
    final clockOut =
        _parseDate(map['clockOutTime']) ?? _parseDate(map['checkOut']);

    return AttendanceRecord(
      id: id,
      userId: map['userId'] ?? map['employeeId'] ?? '',
      date: _parseDate(map['date']) ?? DateTime.now(),
      clockInTime: clockIn,
      clockOutTime: clockOut,
      status: map['status'] ?? 'Absent',
      workingHours: Duration(
        milliseconds: map['workingHoursMs'] ?? map['workingHours'] ?? 0,
      ),
      lateMinutes: map['lateMinutes'] ?? 0,
      overtimeMinutes: map['overtimeMinutes'] ?? map['overtime'] ?? 0,
      breakDuration: Duration(milliseconds: map['breakDuration'] ?? 0),
      createdAt: _parseDate(map['createdAt']),
      breaks:
          (map['breaks'] as List<dynamic>?)
              ?.map((e) => BreakRecord.fromMap(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      // Required fields
      'employeeId': userId,
      'userId': userId,
      'date': date.toIso8601String(),
      'checkIn': clockInTime?.toIso8601String(),
      'checkOut': clockOutTime?.toIso8601String(),
      'workingHours': workingHours.inMilliseconds,
      'breakDuration': breakDuration.inMilliseconds,
      'status': status,
      'lateMinutes': lateMinutes,
      'overtime': overtimeMinutes,
      'createdAt': createdAt != null
          ? createdAt!.toIso8601String()
          : DateTime.now().toIso8601String(),
      // Legacy fields for existing UI compatibility
      'clockInTime': clockInTime?.toIso8601String(),
      'clockOutTime': clockOutTime?.toIso8601String(),
      'workingHoursMs': workingHours.inMilliseconds,
      'overtimeMinutes': overtimeMinutes,
      'breaks': breaks.map((e) => e.toMap()).toList(),
    };
  }
}

class BreakRecord {
  final DateTime startTime;
  final DateTime? endTime;

  BreakRecord({required this.startTime, this.endTime});

  factory BreakRecord.fromMap(Map<String, dynamic> map) {
    return BreakRecord(
      startTime: DateTime.tryParse(map['startTime'].toString()) ?? DateTime.now(),
      endTime: map['endTime'] != null ? DateTime.tryParse(map['endTime'].toString()) : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'startTime': startTime.toIso8601String(),
      'endTime': endTime?.toIso8601String(),
    };
  }
}

class Achievement {
  final String id;
  final String title;
  final String description;
  final String icon;
  final DateTime dateEarned;

  Achievement({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.dateEarned,
  });
}

class SalaryInfo {
  final double basic;
  final double attendanceBonus;
  final double overtimePay;
  final double lateDeduction;

  SalaryInfo({
    required this.basic,
    required this.attendanceBonus,
    required this.overtimePay,
    required this.lateDeduction,
  });

  double get netPay => basic + attendanceBonus + overtimePay - lateDeduction;
}

class OfficeSettingsDataModel {
  final String workDayStart;
  final String workDayEnd;
  final int lateGraceMinutes;
  final double halfDayMinimumHours;
  final String weeklyOffDays;
  final bool overtimeEnabled;
  final bool weekoffOvertimeEnabled;
  final String timezone;
  final String? officeWifiSsid;
  final String? officeWifiBssid;
  final String? officeIpRange;
  final bool allowWfh;
  final bool requireWfhApproval;

  OfficeSettingsDataModel({
    required this.workDayStart,
    required this.workDayEnd,
    required this.lateGraceMinutes,
    required this.halfDayMinimumHours,
    required this.weeklyOffDays,
    required this.overtimeEnabled,
    required this.weekoffOvertimeEnabled,
    required this.timezone,
    this.officeWifiSsid,
    this.officeWifiBssid,
    this.officeIpRange,
    this.allowWfh = true,
    this.requireWfhApproval = false,
  });

  factory OfficeSettingsDataModel.fromJson(Map<String, dynamic> json) {
    return OfficeSettingsDataModel(
      workDayStart: json['work_day_start'] ?? '09:00',
      workDayEnd: json['work_day_end'] ?? '18:00',
      lateGraceMinutes: json['late_grace_minutes'] ?? 15,
      halfDayMinimumHours: (json['half_day_minimum_hours'] as num?)?.toDouble() ?? 4.0,
      weeklyOffDays: json['weekly_off_days'] ?? 'Sunday',
      overtimeEnabled: json['overtime_enabled'] ?? true,
      weekoffOvertimeEnabled: json['weekoff_overtime_enabled'] ?? true,
      timezone: json['timezone'] ?? 'Asia/Kolkata',
      officeWifiSsid: json['office_wifi_ssid'],
      officeWifiBssid: json['office_wifi_bssid'],
      officeIpRange: json['office_ip_range'],
      allowWfh: json['allow_wfh'] ?? true,
      requireWfhApproval: json['require_wfh_approval'] ?? false,
    );
  }
}

class TodayAttendanceStateModel {
  final bool isClockedIn;
  final bool isClockedOut;
  final bool isOnBreak;
  final String status;
  final String todayDate;
  final String? punchIn;
  final String? punchOut;
  final String workingDurationStr;
  final int workingDurationSeconds;
  final int workingMinutes;
  final int lateMinutes;
  final int overtimeMinutes;
  final String scheduledStart;
  final String scheduledEnd;
  final bool isWeekoff;
  final bool isHoliday;
  final String? holidayName;
  // Upgraded attendance fields
  final double targetHours;
  final int targetSeconds;
  final int remainingSeconds;
  final String workMode;
  final String? workSummary;
  final String wfhStatus;
  final bool canResumeDay;
  final int? currentBreakId;
  final String? currentBreakType;
  final int breakDurationSeconds;
  final int totalBreakMinutes;
  final int sessionsCount;
  final String? estimatedFinishTime;
  final bool isAutoClockedOut;

  TodayAttendanceStateModel({
    required this.isClockedIn,
    required this.isClockedOut,
    required this.isOnBreak,
    required this.status,
    required this.todayDate,
    this.punchIn,
    this.punchOut,
    required this.workingDurationStr,
    required this.workingDurationSeconds,
    required this.workingMinutes,
    required this.lateMinutes,
    required this.overtimeMinutes,
    required this.scheduledStart,
    required this.scheduledEnd,
    required this.isWeekoff,
    required this.isHoliday,
    this.holidayName,
    this.targetHours = 8.0,
    this.targetSeconds = 28800,
    this.remainingSeconds = 0,
    this.workMode = 'OFFICE',
    this.workSummary,
    this.wfhStatus = 'APPROVED',
    this.canResumeDay = false,
    this.currentBreakId,
    this.currentBreakType,
    this.breakDurationSeconds = 0,
    this.totalBreakMinutes = 0,
    this.sessionsCount = 0,
    this.estimatedFinishTime,
    this.isAutoClockedOut = false,
  });

  factory TodayAttendanceStateModel.fromJson(Map<String, dynamic> json) {
    return TodayAttendanceStateModel(
      isClockedIn: json['is_clocked_in'] ?? false,
      isClockedOut: json['is_clocked_out'] ?? false,
      isOnBreak: json['is_on_break'] ?? false,
      status: json['status'] ?? 'NOT_STARTED',
      todayDate: json['today_date'] ?? '',
      punchIn: json['punch_in'],
      punchOut: json['punch_out'],
      workingDurationStr: json['working_duration_str'] ?? '00h 00m 00s',
      workingDurationSeconds: json['working_duration_seconds'] ?? 0,
      workingMinutes: json['working_minutes'] ?? 0,
      lateMinutes: json['late_minutes'] ?? 0,
      overtimeMinutes: json['overtime_minutes'] ?? 0,
      scheduledStart: json['scheduled_start'] ?? '09:00',
      scheduledEnd: json['scheduled_end'] ?? '18:00',
      isWeekoff: json['is_weekoff'] ?? false,
      isHoliday: json['is_holiday'] ?? false,
      holidayName: json['holiday_name'],
      targetHours: (json['target_hours'] as num?)?.toDouble() ?? 8.0,
      targetSeconds: json['target_seconds'] ?? 28800,
      remainingSeconds: json['remaining_seconds'] ?? 0,
      workMode: json['work_mode'] ?? 'OFFICE',
      workSummary: json['work_summary'],
      wfhStatus: json['wfh_status'] ?? 'APPROVED',
      canResumeDay: json['can_resume_day'] ?? false,
      currentBreakId: json['current_break_id'],
      currentBreakType: json['current_break_type'],
      breakDurationSeconds: json['break_duration_seconds'] ?? 0,
      totalBreakMinutes: json['total_break_minutes'] ?? 0,
      sessionsCount: json['sessions_count'] ?? 0,
      estimatedFinishTime: json['estimated_finish_time'],
      isAutoClockedOut: json['is_auto_clocked_out'] ?? false,
    );
  }
}

class MonthlySummaryStatsModel {
  final String selectedMonth;
  final int daysInMonth;
  final int scheduledWorkingDays;
  final int effectiveWorkingDays;
  final int presentCount;
  final int absentCount;
  final int lateCount;
  final int leaveCount;
  final int overtimeCount;
  final int overtimeDurationMins;
  final String overtimeDurationStr;
  final double attendancePercentage;
  final int avgWorkingHoursMins;
  final String avgWorkingHoursStr;

  MonthlySummaryStatsModel({
    required this.selectedMonth,
    required this.daysInMonth,
    required this.scheduledWorkingDays,
    required this.effectiveWorkingDays,
    required this.presentCount,
    required this.absentCount,
    required this.lateCount,
    required this.leaveCount,
    required this.overtimeCount,
    required this.overtimeDurationMins,
    required this.overtimeDurationStr,
    required this.attendancePercentage,
    required this.avgWorkingHoursMins,
    required this.avgWorkingHoursStr,
  });

  factory MonthlySummaryStatsModel.fromJson(Map<String, dynamic> json) {
    return MonthlySummaryStatsModel(
      selectedMonth: json['selected_month'] ?? '',
      daysInMonth: json['days_in_month'] ?? 30,
      scheduledWorkingDays: json['scheduled_working_days'] ?? 0,
      effectiveWorkingDays: json['effective_working_days'] ?? 0,
      presentCount: json['present_count'] ?? 0,
      absentCount: json['absent_count'] ?? 0,
      lateCount: json['late_count'] ?? 0,
      leaveCount: json['leave_count'] ?? 0,
      overtimeCount: json['overtime_count'] ?? 0,
      overtimeDurationMins: json['overtime_duration_mins'] ?? 0,
      overtimeDurationStr: json['overtime_duration_str'] ?? '0h 00m',
      attendancePercentage: (json['attendance_percentage'] as num?)?.toDouble() ?? 0.0,
      avgWorkingHoursMins: json['avg_working_hours_mins'] ?? 0,
      avgWorkingHoursStr: json['avg_working_hours_str'] ?? '0h 00m',
    );
  }
}

class CalendarDayDataModel {
  final int day;
  final String date;
  final String dayName;
  final String fullDayName;
  final String status;
  final String checkIn;
  final String checkOut;
  final String workingHoursStr;
  final int workingMinutes;
  final int lateMinutes;
  final int overtimeMinutes;
  final int breakMinutes;
  final String workMode;
  final double targetHours;
  final String? holidayName;
  final bool isToday;
  final bool isFuture;
  final bool isWeekoff;
  final bool isHoliday;

  CalendarDayDataModel({
    required this.day,
    required this.date,
    required this.dayName,
    required this.fullDayName,
    required this.status,
    required this.checkIn,
    required this.checkOut,
    required this.workingHoursStr,
    required this.workingMinutes,
    required this.lateMinutes,
    required this.overtimeMinutes,
    this.breakMinutes = 0,
    this.workMode = 'OFFICE',
    this.targetHours = 8.0,
    this.holidayName,
    required this.isToday,
    required this.isFuture,
    required this.isWeekoff,
    required this.isHoliday,
  });

  factory CalendarDayDataModel.fromJson(Map<String, dynamic> json) {
    return CalendarDayDataModel(
      day: json['day'] ?? 1,
      date: json['date'] ?? '',
      dayName: json['day_name'] ?? '',
      fullDayName: json['full_day_name'] ?? '',
      status: json['status'] ?? 'Absent',
      checkIn: json['check_in'] ?? '--:--',
      checkOut: json['check_out'] ?? '--:--',
      workingHoursStr: json['working_hours_str'] ?? '--h --m',
      workingMinutes: json['working_minutes'] ?? 0,
      lateMinutes: json['late_minutes'] ?? 0,
      overtimeMinutes: json['overtime_minutes'] ?? 0,
      breakMinutes: json['break_minutes'] ?? 0,
      workMode: json['work_mode'] ?? 'OFFICE',
      targetHours: (json['target_hours'] as num?)?.toDouble() ?? 8.0,
      holidayName: json['holiday_name'],
      isToday: json['is_today'] ?? false,
      isFuture: json['is_future'] ?? false,
      isWeekoff: json['is_weekoff'] ?? false,
      isHoliday: json['is_holiday'] ?? false,
    );
  }
}

class WeeklyDayDataModel {
  final String dayName;
  final String date;
  final int dayNum;
  final double workingHours;
  final int workingMinutes;
  final int overtimeMinutes;
  final String status;
  final bool isWeekoff;

  WeeklyDayDataModel({
    required this.dayName,
    required this.date,
    required this.dayNum,
    required this.workingHours,
    required this.workingMinutes,
    required this.overtimeMinutes,
    required this.status,
    required this.isWeekoff,
  });

  factory WeeklyDayDataModel.fromJson(Map<String, dynamic> json) {
    return WeeklyDayDataModel(
      dayName: json['day_name'] ?? '',
      date: json['date'] ?? '',
      dayNum: json['day_num'] ?? 1,
      workingHours: (json['working_hours'] as num?)?.toDouble() ?? 0.0,
      workingMinutes: json['working_minutes'] ?? 0,
      overtimeMinutes: json['overtime_minutes'] ?? 0,
      status: json['status'] ?? 'absent',
      isWeekoff: json['is_weekoff'] ?? false,
    );
  }
}

class WeeklyAnalyticsModel {
  final String weekLabel;
  final List<WeeklyDayDataModel> days;
  final String totalWorkingHours;
  final String totalOvertimeHours;
  final int lateArrivals;
  final double attendancePercentage;

  WeeklyAnalyticsModel({
    required this.weekLabel,
    required this.days,
    required this.totalWorkingHours,
    required this.totalOvertimeHours,
    required this.lateArrivals,
    required this.attendancePercentage,
  });

  factory WeeklyAnalyticsModel.fromJson(Map<String, dynamic> json) {
    return WeeklyAnalyticsModel(
      weekLabel: json['week_label'] ?? '',
      days: (json['days'] as List<dynamic>?)
              ?.map((e) => WeeklyDayDataModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      totalWorkingHours: json['total_working_hours'] ?? '0h 00m',
      totalOvertimeHours: json['total_overtime_hours'] ?? '0h 00m',
      lateArrivals: json['late_arrivals'] ?? 0,
      attendancePercentage: (json['attendance_percentage'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class DailyGraphPointModel {
  final int day;
  final String date;
  final String dayName;
  final double workingHours;
  final double overtimeHours;
  final double targetHours;
  final String status;

  DailyGraphPointModel({
    required this.day,
    required this.date,
    required this.dayName,
    required this.workingHours,
    required this.overtimeHours,
    required this.targetHours,
    required this.status,
  });

  factory DailyGraphPointModel.fromJson(Map<String, dynamic> json) {
    return DailyGraphPointModel(
      day: json['day'] ?? 1,
      date: json['date'] ?? '',
      dayName: json['day_name'] ?? '',
      workingHours: (json['working_hours'] as num?)?.toDouble() ?? 0.0,
      overtimeHours: (json['overtime_hours'] as num?)?.toDouble() ?? 0.0,
      targetHours: (json['target_hours'] as num?)?.toDouble() ?? 8.0,
      status: json['status'] ?? 'absent',
    );
  }
}

class AttendanceDashboardData {
  final String employeeId;
  final String employeeName;
  final String selectedMonth;
  final OfficeSettingsDataModel officeSettings;
  final TodayAttendanceStateModel todayState;
  final MonthlySummaryStatsModel monthlySummary;
  final List<CalendarDayDataModel> calendarDays;
  final WeeklyAnalyticsModel weeklyAnalytics;
  final List<DailyGraphPointModel> dailyGraph;

  AttendanceDashboardData({
    required this.employeeId,
    required this.employeeName,
    required this.selectedMonth,
    required this.officeSettings,
    required this.todayState,
    required this.monthlySummary,
    required this.calendarDays,
    required this.weeklyAnalytics,
    required this.dailyGraph,
  });

  factory AttendanceDashboardData.fromJson(Map<String, dynamic> json) {
    return AttendanceDashboardData(
      employeeId: json['employee_id'] ?? '',
      employeeName: json['employee_name'] ?? '',
      selectedMonth: json['selected_month'] ?? '',
      officeSettings: OfficeSettingsDataModel.fromJson(
        json['office_settings'] as Map<String, dynamic>? ?? {},
      ),
      todayState: TodayAttendanceStateModel.fromJson(
        json['today_state'] as Map<String, dynamic>? ?? {},
      ),
      monthlySummary: MonthlySummaryStatsModel.fromJson(
        json['monthly_summary'] as Map<String, dynamic>? ?? {},
      ),
      calendarDays: (json['calendar_days'] as List<dynamic>?)
              ?.map((e) => CalendarDayDataModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      weeklyAnalytics: WeeklyAnalyticsModel.fromJson(
        json['weekly_analytics'] as Map<String, dynamic>? ?? {},
      ),
      dailyGraph: (json['daily_graph'] as List<dynamic>?)
              ?.map((e) => DailyGraphPointModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

class AttendanceCorrectionModel {
  final int id;
  final String employeeId;
  final String? employeeName;
  final String attendanceDate;
  final String? requestedPunchIn;
  final String? requestedPunchOut;
  final String reason;
  final String status; // PENDING, APPROVED, REJECTED
  final String? reviewedBy;
  final String? reviewNote;
  final String? reviewedAt;
  final String createdAt;

  AttendanceCorrectionModel({
    required this.id,
    required this.employeeId,
    this.employeeName,
    required this.attendanceDate,
    this.requestedPunchIn,
    this.requestedPunchOut,
    required this.reason,
    required this.status,
    this.reviewedBy,
    this.reviewNote,
    this.reviewedAt,
    required this.createdAt,
  });

  factory AttendanceCorrectionModel.fromJson(Map<String, dynamic> json) {
    return AttendanceCorrectionModel(
      id: json['id'] ?? 0,
      employeeId: json['employee_id'] ?? '',
      employeeName: json['employee_name'],
      attendanceDate: json['attendance_date'] ?? '',
      requestedPunchIn: json['requested_punch_in'],
      requestedPunchOut: json['requested_punch_out'],
      reason: json['reason'] ?? '',
      status: json['status'] ?? 'PENDING',
      reviewedBy: json['reviewed_by'],
      reviewNote: json['review_note'],
      reviewedAt: json['reviewed_at'],
      createdAt: json['created_at'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'employee_id': employeeId,
      'employee_name': employeeName,
      'attendance_date': attendanceDate,
      'requested_punch_in': requestedPunchIn,
      'requested_punch_out': requestedPunchOut,
      'reason': reason,
      'status': status,
      'reviewed_by': reviewedBy,
      'review_note': reviewNote,
      'reviewed_at': reviewedAt,
      'created_at': createdAt,
    };
  }
}

class WfhRequestModel {
  final int id;
  final String employeeId;
  final String employeeName;
  final String department;
  final String attendanceDate;
  final String? punchIn;
  final String? punchOut;
  final String workingHours;
  final int workingMinutes;
  final String? workSummary;
  final String wfhStatus; // PENDING, APPROVED, REJECTED
  final String status;
  final DateTime? createdAt;

  WfhRequestModel({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.department,
    required this.attendanceDate,
    this.punchIn,
    this.punchOut,
    required this.workingHours,
    this.workingMinutes = 0,
    this.workSummary,
    this.wfhStatus = 'APPROVED',
    this.status = 'PRESENT',
    this.createdAt,
  });

  factory WfhRequestModel.fromJson(Map<String, dynamic> json) {
    return WfhRequestModel(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id'].toString()) ?? 0,
      employeeId: json['employee_id'] ?? '',
      employeeName: json['employee_name'] ?? json['employee_id'] ?? '',
      department: json['department'] ?? 'General',
      attendanceDate: json['attendance_date'] ?? '',
      punchIn: json['punch_in'],
      punchOut: json['punch_out'],
      workingHours: json['working_hours'] ?? '0h 00m',
      workingMinutes: json['working_minutes'] ?? 0,
      workSummary: json['work_summary'],
      wfhStatus: json['wfh_status'] ?? 'APPROVED',
      status: json['status'] ?? 'PRESENT',
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
    );
  }
}

