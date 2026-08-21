import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/attendance_model.dart';
import '../services/attendance_service.dart';

class AttendanceState {
  final DateTime? clockInTime;
  final DateTime? clockOutTime;
  final bool isLoading;
  final AttendanceRecord? todayRecord;
  final List<AttendanceRecord> history;
  final List<Achievement> achievements;
  final SalaryInfo? salaryInfo;
  final bool isOnBreak;
  final DateTime? breakStartTime;
  final DateTime? breakEndTime;
  final Duration totalBreakDuration;
  final DateTime selectedMonth;
  final AttendanceDashboardData? dashboardData;

  AttendanceState({
    this.clockInTime,
    this.clockOutTime,
    this.isLoading = false,
    this.todayRecord,
    this.history = const [],
    this.achievements = const [],
    this.salaryInfo,
    this.isOnBreak = false,
    this.breakStartTime,
    this.breakEndTime,
    this.totalBreakDuration = Duration.zero,
    DateTime? selectedMonth,
    this.dashboardData,
  }) : selectedMonth = selectedMonth ?? DateTime.now();

  AttendanceState copyWith({
    DateTime? clockInTime,
    bool clearClockIn = false,
    DateTime? clockOutTime,
    bool clearClockOut = false,
    bool? isLoading,
    AttendanceRecord? todayRecord,
    List<AttendanceRecord>? history,
    List<Achievement>? achievements,
    SalaryInfo? salaryInfo,
    bool? isOnBreak,
    DateTime? breakStartTime,
    bool clearBreakStartTime = false,
    DateTime? breakEndTime,
    bool clearBreakEndTime = false,
    Duration? totalBreakDuration,
    DateTime? selectedMonth,
    AttendanceDashboardData? dashboardData,
  }) {
    return AttendanceState(
      clockInTime: clearClockIn ? null : (clockInTime ?? this.clockInTime),
      clockOutTime: clearClockOut ? null : (clockOutTime ?? this.clockOutTime),
      isLoading: isLoading ?? this.isLoading,
      todayRecord: todayRecord ?? this.todayRecord,
      history: history ?? this.history,
      achievements: achievements ?? this.achievements,
      salaryInfo: salaryInfo ?? this.salaryInfo,
      isOnBreak: isOnBreak ?? this.isOnBreak,
      breakStartTime: clearBreakStartTime
          ? null
          : (breakStartTime ?? this.breakStartTime),
      breakEndTime: clearBreakEndTime
          ? null
          : (breakEndTime ?? this.breakEndTime),
      totalBreakDuration: totalBreakDuration ?? this.totalBreakDuration,
      selectedMonth: selectedMonth ?? this.selectedMonth,
      dashboardData: dashboardData ?? this.dashboardData,
    );
  }
}

final attendanceServiceProvider = Provider((ref) => AttendanceService());

class AttendanceNotifier extends Notifier<AttendanceState> {
  @override
  AttendanceState build() {
    final initialState = AttendanceState(
      isLoading: true,
      selectedMonth: DateTime.now(),
    );

    Future.microtask(() => _loadRealData());

    return initialState;
  }

  Future<void> setMonth(DateTime month) async {
    state = state.copyWith(selectedMonth: month, isLoading: true);
    await _loadRealData();
  }

  Future<void> _loadRealData() async {
    try {
      final monthStr = "${state.selectedMonth.year.toString().padLeft(4, '0')}-${state.selectedMonth.month.toString().padLeft(2, '0')}";
      final dashboardData = await ref.read(attendanceServiceProvider).getAttendanceDashboard(monthStr);
      final records = await ref.read(attendanceServiceProvider).getMyAttendance();
      
      AttendanceRecord? todayRecord;
      DateTime? clockInTime;
      DateTime? clockOutTime;
      
      if (dashboardData != null) {
        final ts = dashboardData.todayState;
        if (ts.punchIn != null && ts.punchIn!.isNotEmpty) {
          // Parse the actual punch_in time string from API (format: "09:30 AM")
          clockInTime = _parsePunchTimeString(ts.punchIn!);
        }
        if (ts.punchOut != null && ts.punchOut!.isNotEmpty) {
          // Parse the actual punch_out time string from API
          clockOutTime = _parsePunchTimeString(ts.punchOut!);
        }
      }

      if (records.isNotEmpty) {
        final today = DateTime.now();
        final potentialToday = records.first;
        if (potentialToday.date.year == today.year && 
            potentialToday.date.month == today.month && 
            potentialToday.date.day == today.day) {
          todayRecord = potentialToday;
          if (potentialToday.clockInTime != null) {
            clockInTime = potentialToday.clockInTime;
          }
          if (potentialToday.clockOutTime != null) {
            clockOutTime = potentialToday.clockOutTime;
          }
        }
      }

      state = state.copyWith(
        history: records,
        todayRecord: todayRecord,
        clockInTime: clockInTime,
        clockOutTime: clockOutTime,
        dashboardData: dashboardData,
        isLoading: false,
      );
    } catch (e) {
      debugPrint("Failed to load real attendance data: $e");
      state = state.copyWith(isLoading: false);
    }
  }

  Future<String?> clockIn() async {
    final previousState = state;
    state = state.copyWith(
      isLoading: true,
    );
    try {
      final error = await ref.read(attendanceServiceProvider).clockIn();
      if (error == null) {
        await _loadRealData();
        return null;
      } else {
        state = previousState;
        return error;
      }
    } catch (e) {
      debugPrint("Error clocking in: $e");
      state = previousState;
      return e.toString();
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<String?> clockOut() async {
    if (state.clockInTime == null && state.dashboardData?.todayState.punchIn == null) {
      return "Please clock in first.";
    }

    final now = DateTime.now();
    final duration = state.clockInTime != null
        ? (now.difference(state.clockInTime!) - state.totalBreakDuration)
        : Duration(seconds: state.dashboardData?.todayState.workingDurationSeconds ?? 0);

    state = state.copyWith(clockOutTime: now, isOnBreak: false, isLoading: true);

    try {
      final error = await ref.read(attendanceServiceProvider).clockOut(null, duration);
      if (error == null) {
        await _loadRealData();
        return null;
      } else {
        return error;
      }
    } catch (e) {
      debugPrint("Error clocking out: $e");
      return e.toString();
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> startBreak() async {
    if ((state.clockInTime == null && state.dashboardData?.todayState.punchIn == null) || state.isOnBreak) return;
    state = state.copyWith(
      isLoading: true,
      isOnBreak: true,
      breakStartTime: DateTime.now(),
      clearBreakEndTime: true,
    );
    try {
      final durationSoFar = state.clockInTime != null 
          ? DateTime.now().difference(state.clockInTime!)
          : Duration(seconds: state.dashboardData?.todayState.workingDurationSeconds ?? 0);
      await ref
          .read(attendanceServiceProvider)
          .startBreak('', durationSoFar);
    } catch (e) {
      debugPrint("Error starting break: $e");
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> endBreak() async {
    if (!state.isOnBreak) return;
    state = state.copyWith(isLoading: true, isOnBreak: false);
    try {
      await ref.read(attendanceServiceProvider).endBreak('');
      if (state.breakStartTime != null) {
        final breakDuration = DateTime.now().difference(state.breakStartTime!);
        state = state.copyWith(
          clockInTime: state.clockInTime?.add(breakDuration),
          breakEndTime: DateTime.now(),
          totalBreakDuration: state.totalBreakDuration + breakDuration,
        );
      }
    } catch (e) {
      debugPrint("Error ending break: $e");
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  String get currentDuration {
    if (state.dashboardData != null) {
      final ts = state.dashboardData!.todayState;
      if (!ts.isClockedIn && !ts.isClockedOut) return "00h 00m 00s";
      if (ts.isClockedOut) {
        return _formatDuration(Duration(seconds: ts.workingDurationSeconds));
      }
      if (state.clockInTime != null) {
        return _formatDuration(
          DateTime.now().difference(state.clockInTime!) - state.totalBreakDuration,
        );
      }
      return _formatDuration(Duration(seconds: ts.workingDurationSeconds));
    }

    if (state.clockInTime == null) return "00h 00m 00s";
    if (state.clockOutTime != null) {
      return _formatDuration(
        state.clockOutTime!.difference(state.clockInTime!) -
            state.totalBreakDuration,
      );
    }
    return _formatDuration(
      DateTime.now().difference(state.clockInTime!) - state.totalBreakDuration,
    );
  }

  int get currentDurationInSeconds {
    if (state.dashboardData != null) {
      final ts = state.dashboardData!.todayState;
      if (!ts.isClockedIn && !ts.isClockedOut) return 0;
      if (ts.isClockedOut) return ts.workingDurationSeconds;
      if (state.clockInTime != null) {
        return DateTime.now().difference(state.clockInTime!).inSeconds;
      }
      return ts.workingDurationSeconds;
    }

    if (state.clockInTime == null) return 0;
    if (state.clockOutTime != null) {
      return state.clockOutTime!.difference(state.clockInTime!).inSeconds;
    }
    return DateTime.now().difference(state.clockInTime!).inSeconds;
  }

  Duration get currentBreakDuration {
    if (state.isOnBreak && state.breakStartTime != null) {
      return state.totalBreakDuration +
          DateTime.now().difference(state.breakStartTime!);
    }
    return state.totalBreakDuration;
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);

    final hStr = hours.toString().padLeft(2, '0');
    final mStr = minutes.toString().padLeft(2, '0');
    final sStr = seconds.toString().padLeft(2, '0');

    return '${hStr}h ${mStr}m ${sStr}s';
  }

  /// Parses punch time strings like "09:30 AM" or "17:45" returned from the API
  /// and returns a DateTime for today at that time.
  static DateTime? _parsePunchTimeString(String timeStr) {
    try {
      final now = DateTime.now();
      final s = timeStr.trim();
      // Handle 12-hour format: "09:30 AM" or "09:30 PM"
      final amPmMatch = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false).firstMatch(s);
      if (amPmMatch != null) {
        int h = int.parse(amPmMatch.group(1)!);
        final m = int.parse(amPmMatch.group(2)!);
        final meridiem = amPmMatch.group(3)!.toUpperCase();
        if (meridiem == 'PM' && h != 12) h += 12;
        if (meridiem == 'AM' && h == 12) h = 0;
        return DateTime(now.year, now.month, now.day, h, m);
      }
      // Handle 24-hour format: "17:45" or "09:30"
      final militaryMatch = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(s);
      if (militaryMatch != null) {
        final h = int.parse(militaryMatch.group(1)!);
        final m = int.parse(militaryMatch.group(2)!);
        return DateTime(now.year, now.month, now.day, h, m);
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}

final attendanceProvider =
    NotifierProvider<AttendanceNotifier, AttendanceState>(() {
      return AttendanceNotifier();
    });

