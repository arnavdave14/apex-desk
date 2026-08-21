import '../models/attendance_model.dart';

class DemoAttendanceData {
  /// Attendance records for demo employee (Aarav Sharma - EMP001 / mock_user_123)
  static List<AttendanceRecord> getEmployeeAttendanceHistory(String userId) {
    final now = DateTime.now();
    final List<AttendanceRecord> records = [];

    // Generate past 30 days of attendance
    for (int i = 0; i < 30; i++) {
      final date = now.subtract(Duration(days: i));
      final isWeekend = date.weekday == DateTime.saturday || date.weekday == DateTime.sunday;
      final docId = "${userId}_${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";

      if (isWeekend) {
        records.add(
          AttendanceRecord(
            id: docId,
            userId: userId,
            date: DateTime(date.year, date.month, date.day),
            status: 'Holiday / Weekend',
            workingHours: Duration.zero,
            createdAt: date,
          ),
        );
      } else if (i == 0) {
        // Today - currently working
        final clockIn = DateTime(date.year, date.month, date.day, 9, 18);
        records.add(
          AttendanceRecord(
            id: docId,
            userId: userId,
            date: DateTime(date.year, date.month, date.day),
            clockInTime: clockIn,
            clockOutTime: null,
            status: 'On Time',
            workingHours: now.difference(clockIn),
            lateMinutes: 0,
            overtimeMinutes: 0,
            breakDuration: const Duration(minutes: 30),
            createdAt: clockIn,
          ),
        );
      } else if (i == 6) {
        // On Leave day
        records.add(
          AttendanceRecord(
            id: docId,
            userId: userId,
            date: DateTime(date.year, date.month, date.day),
            status: 'On Leave',
            workingHours: Duration.zero,
            createdAt: date,
          ),
        );
      } else if (i % 7 == 3) {
        // Late arrival
        final clockIn = DateTime(date.year, date.month, date.day, 10, 15);
        final clockOut = DateTime(date.year, date.month, date.day, 19, 0);
        records.add(
          AttendanceRecord(
            id: docId,
            userId: userId,
            date: DateTime(date.year, date.month, date.day),
            clockInTime: clockIn,
            clockOutTime: clockOut,
            status: 'Late',
            workingHours: const Duration(hours: 8, minutes: 15),
            lateMinutes: 45,
            overtimeMinutes: 30,
            breakDuration: const Duration(minutes: 45),
            createdAt: clockIn,
          ),
        );
      } else {
        // Normal On-Time day
        final clockIn = DateTime(date.year, date.month, date.day, 9, 15 + (i % 10));
        final clockOut = DateTime(date.year, date.month, date.day, 18, 30 + (i % 20));
        records.add(
          AttendanceRecord(
            id: docId,
            userId: userId,
            date: DateTime(date.year, date.month, date.day),
            clockInTime: clockIn,
            clockOutTime: clockOut,
            status: 'On Time',
            workingHours: const Duration(hours: 8, minutes: 45),
            lateMinutes: 0,
            overtimeMinutes: 20,
            breakDuration: const Duration(minutes: 45),
            createdAt: clockIn,
          ),
        );
      }
    }

    return records;
  }

  /// Achievements for employee attendance
  static List<Achievement> getAchievements() {
    return [
      Achievement(
        id: 'ach_1',
        title: 'Punctuality Star',
        description: 'Completed 15 consecutive days with zero late punch-ins.',
        icon: 'star',
        dateEarned: DateTime(2026, 8, 1),
      ),
      Achievement(
        id: 'ach_2',
        title: 'Sprint Champion',
        description: 'Logged 45+ effective development hours during Sprint 14.',
        icon: 'award',
        dateEarned: DateTime(2026, 7, 25),
      ),
      Achievement(
        id: 'ach_3',
        title: 'Perfect Attendance - July',
        description: '100% attendance recorded throughout July 2026.',
        icon: 'medal',
        dateEarned: DateTime(2026, 7, 31),
      ),
      Achievement(
        id: 'ach_4',
        title: 'Early Bird',
        description: 'First to punch in for 5 consecutive office mornings.',
        icon: 'zap',
        dateEarned: DateTime(2026, 7, 10),
      ),
    ];
  }

  /// Default Salary Breakdown Info for demo employee
  static SalaryInfo getSalaryInfo() {
    return SalaryInfo(
      basic: 65000,
      attendanceBonus: 5000,
      overtimePay: 2400,
      lateDeduction: 0,
    );
  }
}
