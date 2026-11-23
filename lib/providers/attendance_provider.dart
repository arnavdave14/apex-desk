import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../models/attendance_model.dart';
import '../services/attendance_service.dart';
import 'activity_log_provider.dart';
import 'auth_provider.dart';

class AttendanceState {
  final DateTime? clockInTime;
  final DateTime? clockOutTime;
  final bool isLoading;
  final AttendanceRecord? todayRecord;
  final List<AttendanceRecord> history;
  final List<Achievement> achievements;
  final SalaryInfo? salaryInfo;
  final bool isOnBreak;
  final String? currentBreakType;
  final DateTime? breakStartTime;
  final DateTime? breakEndTime;
  final Duration totalBreakDuration;
  final DateTime selectedMonth;
  final AttendanceDashboardData? dashboardData;
  // Upgraded live attendance fields
  final int liveWorkedSeconds;
  final int liveRemainingSeconds;
  final int liveBreakSeconds;
  final String workMode;
  final double targetHours;
  final bool canResumeDay;
  final int sessionsCount;
  final List<AttendanceCorrectionModel> corrections;

  AttendanceState({
    this.clockInTime,
    this.clockOutTime,
    this.isLoading = false,
    this.todayRecord,
    this.history = const [],
    this.achievements = const [],
    this.salaryInfo,
    this.isOnBreak = false,
    this.currentBreakType,
    this.breakStartTime,
    this.breakEndTime,
    this.totalBreakDuration = Duration.zero,
    DateTime? selectedMonth,
    this.dashboardData,
    this.liveWorkedSeconds = 0,
    this.liveRemainingSeconds = 28800,
    this.liveBreakSeconds = 0,
    this.workMode = 'OFFICE',
    this.targetHours = 8.0,
    this.canResumeDay = false,
    this.sessionsCount = 0,
    this.corrections = const [],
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
    String? currentBreakType,
    bool clearCurrentBreakType = false,
    DateTime? breakStartTime,
    bool clearBreakStartTime = false,
    DateTime? breakEndTime,
    bool clearBreakEndTime = false,
    Duration? totalBreakDuration,
    DateTime? selectedMonth,
    AttendanceDashboardData? dashboardData,
    int? liveWorkedSeconds,
    int? liveRemainingSeconds,
    int? liveBreakSeconds,
    String? workMode,
    double? targetHours,
    bool? canResumeDay,
    int? sessionsCount,
    List<AttendanceCorrectionModel>? corrections,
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
      currentBreakType: clearCurrentBreakType ? null : (currentBreakType ?? this.currentBreakType),
      breakStartTime: clearBreakStartTime
          ? null
          : (breakStartTime ?? this.breakStartTime),
      breakEndTime: clearBreakEndTime
          ? null
          : (breakEndTime ?? this.breakEndTime),
      totalBreakDuration: totalBreakDuration ?? this.totalBreakDuration,
      selectedMonth: selectedMonth ?? this.selectedMonth,
      dashboardData: dashboardData ?? this.dashboardData,
      liveWorkedSeconds: liveWorkedSeconds ?? this.liveWorkedSeconds,
      liveRemainingSeconds: liveRemainingSeconds ?? this.liveRemainingSeconds,
      liveBreakSeconds: liveBreakSeconds ?? this.liveBreakSeconds,
      workMode: workMode ?? this.workMode,
      targetHours: targetHours ?? this.targetHours,
      canResumeDay: canResumeDay ?? this.canResumeDay,
      sessionsCount: sessionsCount ?? this.sessionsCount,
      corrections: corrections ?? this.corrections,
    );
  }
}

final attendanceServiceProvider = Provider((ref) => AttendanceService());

class AttendanceNotifier extends Notifier<AttendanceState> {
  Timer? _liveTimer;
  Timer? _dayChangeTimer;
  DateTime? _lastLoadedDate;

  @override
  AttendanceState build() {
    // Automatically rebuild and reload when the authenticated / impersonated user changes
    ref.watch(currentUserProvider.select((user) => user.value?.uid));

    final initialState = AttendanceState(
      isLoading: true,
      selectedMonth: DateTime.now(),
    );

    ref.onDispose(() {
      _liveTimer?.cancel();
      _dayChangeTimer?.cancel();
    });

    _startDayChangeDetector();
    Future.microtask(() => _loadRealData());

    return initialState;
  }

  void _startDayChangeDetector() {
    _dayChangeTimer?.cancel();
    _dayChangeTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      final now = DateTime.now();
      if (_lastLoadedDate != null &&
          (now.day != _lastLoadedDate!.day ||
              now.month != _lastLoadedDate!.month ||
              now.year != _lastLoadedDate!.year)) {
        debugPrint(
            "[AttendanceNotifier] Day change detected ($_lastLoadedDate -> $now). Auto-refreshing dashboard.");
        _lastLoadedDate = now;
        _loadRealData();
      }
    });
  }

  Future<void> setMonth(DateTime month) async {
    state = state.copyWith(selectedMonth: month);
    await _loadRealData();
  }

  Future<void> refreshDashboard() async {
    await _loadRealData();
  }

  Future<void> _loadRealData() async {
    try {
      _lastLoadedDate = DateTime.now();
      final monthStr = "${state.selectedMonth.year.toString().padLeft(4, '0')}-${state.selectedMonth.month.toString().padLeft(2, '0')}";
      final dashboardData = await ref.read(attendanceServiceProvider).getAttendanceDashboard(monthStr);
      final records = await ref.read(attendanceServiceProvider).getMyAttendance();
      final corrections = await ref.read(attendanceServiceProvider).getRegularizationRequests();
      
      AttendanceRecord? todayRecord;
      DateTime? clockInTime;
      DateTime? clockOutTime;
      int workedSeconds = 0;
      int remainingSeconds = 28800;
      int breakSeconds = 0;
      String currentWorkMode = 'OFFICE';
      double targetH = 8.0;
      bool canResume = false;
      int sCount = 0;
      bool onBreak = false;
      String? breakType;
      
      if (dashboardData != null) {
        final ts = dashboardData.todayState;
        final now = DateTime.now();
        final todayStr = "${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";
        final isTodayMatch = ts.todayDate.isEmpty || ts.todayDate == todayStr;

        if (isTodayMatch) {
          if (ts.punchIn != null && ts.punchIn!.isNotEmpty) {
            clockInTime = _parsePunchTimeString(ts.punchIn!);
          }
          if (ts.punchOut != null && ts.punchOut!.isNotEmpty) {
            clockOutTime = _parsePunchTimeString(ts.punchOut!);
          }
          workedSeconds = ts.workingDurationSeconds;
          remainingSeconds = ts.remainingSeconds;
          breakSeconds = ts.breakDurationSeconds;
          currentWorkMode = ts.workMode;
          targetH = ts.targetHours;
          canResume = ts.canResumeDay;
          sCount = ts.sessionsCount;
          onBreak = ts.isOnBreak;
          breakType = ts.currentBreakType;
        } else {
          // Stale todayState from yesterday before backend refreshed: reset to clean day
          clockInTime = null;
          clockOutTime = null;
          workedSeconds = 0;
          remainingSeconds = (targetH * 3600).toInt();
          breakSeconds = 0;
          canResume = false;
          sCount = 0;
          onBreak = false;
          breakType = null;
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
          if (potentialToday.clockOutTime != null && !(dashboardData?.todayState.isClockedIn ?? false)) {
            clockOutTime = potentialToday.clockOutTime;
          }
        }
      }

      state = state.copyWith(
        history: records,
        corrections: corrections,
        todayRecord: todayRecord,
        clockInTime: clockInTime,
        clockOutTime: clockOutTime,
        dashboardData: dashboardData,
        liveWorkedSeconds: workedSeconds,
        liveRemainingSeconds: remainingSeconds,
        liveBreakSeconds: breakSeconds,
        workMode: currentWorkMode,
        targetHours: targetH,
        canResumeDay: canResume,
        sessionsCount: sCount,
        isOnBreak: onBreak,
        currentBreakType: breakType,
        isLoading: false,
      );

      _manageTimer();
    } catch (e) {
      debugPrint("Failed to load real attendance data: $e");
      state = state.copyWith(isLoading: false);
    }
  }

  void _manageTimer() {
    _liveTimer?.cancel();
    _liveTimer = null;

    final isClockedIn = state.dashboardData?.todayState.isClockedIn ?? false;
    if (isClockedIn) {
      _liveTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (state.isOnBreak) {
          // Employee is on break: increment break time, pause worked time
          state = state.copyWith(
            liveBreakSeconds: state.liveBreakSeconds + 1,
          );
        } else {
          // Employee is working: increment worked time, decrement remaining time
          final newWorked = state.liveWorkedSeconds + 1;
          final newRemaining = (state.liveRemainingSeconds > 0) ? state.liveRemainingSeconds - 1 : 0;
          state = state.copyWith(
            liveWorkedSeconds: newWorked,
            liveRemainingSeconds: newRemaining,
          );
        }
      });
    }
  }

  void setWorkMode(String mode) {
    state = state.copyWith(workMode: mode);
  }

  Future<String?> clockIn([String workMode = 'OFFICE']) async {
    if (state.isLoading) return null;
    final isAlreadyIn = state.dashboardData?.todayState.isClockedIn ?? false;
    if (isAlreadyIn) {
      return "Already clocked in. An active session is currently running.";
    }

    final previousState = state;
    state = state.copyWith(isLoading: true);
    try {
      final error = await ref.read(attendanceServiceProvider).clockIn(workMode);
      if (error == null) {
        await _loadRealData();
        try {
          final userName = ref.read(currentUserProvider).value?.name ?? 'Employee';
          ref.read(activityLogProvider.notifier).addLog(
                module: 'Attendance',
                description:
                    '$userName clocked in ($workMode) at ${DateFormat('hh:mm a').format(DateTime.now())}',
                performedBy: userName,
              );
        } catch (_) {}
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

  Future<String?> clockOut([String? workSummary]) async {
    if (state.isLoading) return null;
    final isClockedIn = state.dashboardData?.todayState.isClockedIn ?? false;
    if (!isClockedIn && state.clockInTime == null && state.dashboardData?.todayState.punchIn == null) {
      return "Please clock in first.";
    }

    _liveTimer?.cancel();
    _liveTimer = null;

    state = state.copyWith(isLoading: true);

    try {
      final error = await ref.read(attendanceServiceProvider).clockOut(workSummary);
      if (error == null) {
        await _loadRealData();
        try {
          final userName = ref.read(currentUserProvider).value?.name ?? 'Employee';
          ref.read(activityLogProvider.notifier).addLog(
                module: 'Attendance',
                description:
                    '$userName clocked out at ${DateFormat('hh:mm a').format(DateTime.now())}',
                performedBy: userName,
              );
        } catch (_) {}
        return null;
      } else {
        _manageTimer();
        return error;
      }
    } catch (e) {
      debugPrint("Error clocking out: $e");
      _manageTimer();
      return e.toString();
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<String?> undoClockOut() async {
    if (state.isLoading) return null;
    state = state.copyWith(isLoading: true);
    try {
      final error = await ref.read(attendanceServiceProvider).undoClockOut();
      if (error == null) {
        await _loadRealData();
        try {
          final userName = ref.read(currentUserProvider).value?.name ?? 'Employee';
          ref.read(activityLogProvider.notifier).addLog(
                module: 'Attendance',
                description:
                    '$userName reverted accidental clock-out at ${DateFormat('hh:mm a').format(DateTime.now())}',
                performedBy: userName,
              );
        } catch (_) {}
        return null;
      } else {
        return error;
      }
    } catch (e) {
      debugPrint("Error undoing clock out: $e");
      return e.toString();
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<String?> startBreak([String breakType = 'GENERAL']) async {
    if (state.isLoading) return null;
    final isClockedIn = state.dashboardData?.todayState.isClockedIn ?? false;
    if (!isClockedIn || state.isOnBreak) {
      return "Cannot start break: Employee is not actively clocked in or already on break.";
    }

    state = state.copyWith(
      isLoading: true,
      isOnBreak: true,
      currentBreakType: breakType,
      breakStartTime: DateTime.now(),
      clearBreakEndTime: true,
    );

    try {
      final error = await ref.read(attendanceServiceProvider).startBreak(breakType);
      if (error != null) {
        await _loadRealData();
        return error;
      }
      await _loadRealData();
      return null;
    } catch (e) {
      debugPrint("Error starting break: $e");
      await _loadRealData();
      return e.toString();
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<String?> endBreak() async {
    if (state.isLoading) return null;
    if (!state.isOnBreak) return "No active break to end.";
    state = state.copyWith(isLoading: true, isOnBreak: false);
    try {
      final error = await ref.read(attendanceServiceProvider).endBreak();
      if (error != null) {
        await _loadRealData();
        return error;
      }
      await _loadRealData();
      return null;
    } catch (e) {
      debugPrint("Error ending break: $e");
      await _loadRealData();
      return e.toString();
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<String?> submitRegularization({
    required String attendanceDate,
    String? requestedPunchIn,
    String? requestedPunchOut,
    required String reason,
  }) async {
    state = state.copyWith(isLoading: true);
    try {
      final error = await ref.read(attendanceServiceProvider).submitRegularization(
        attendanceDate: attendanceDate,
        requestedPunchIn: requestedPunchIn,
        requestedPunchOut: requestedPunchOut,
        reason: reason,
      );
      if (error == null) {
        await _loadRealData();
      }
      return error;
    } catch (e) {
      return e.toString();
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  String get currentDuration {
    return _formatDuration(Duration(seconds: state.liveWorkedSeconds));
  }

  String get remainingDurationStr {
    return _formatDuration(Duration(seconds: state.liveRemainingSeconds));
  }

  String get currentBreakDurationStr {
    return _formatDuration(Duration(seconds: state.liveBreakSeconds));
  }

  double get targetProgressRatio {
    final targetSec = (state.targetHours * 3600).round();
    if (targetSec <= 0) return 0.0;
    return (state.liveWorkedSeconds / targetSec).clamp(0.0, 1.0);
  }

  int get currentDurationInSeconds {
    return state.liveWorkedSeconds;
  }

  Duration get currentBreakDuration {
    return Duration(seconds: state.liveBreakSeconds);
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

  static DateTime? _parsePunchTimeString(String timeStr) {
    try {
      final now = DateTime.now();
      final s = timeStr.trim();
      final amPmMatch = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false).firstMatch(s);
      if (amPmMatch != null) {
        int h = int.parse(amPmMatch.group(1)!);
        final m = int.parse(amPmMatch.group(2)!);
        final meridiem = amPmMatch.group(3)!.toUpperCase();
        if (meridiem == 'PM' && h != 12) h += 12;
        if (meridiem == 'AM' && h == 12) h = 0;
        return DateTime(now.year, now.month, now.day, h, m);
      }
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


