class DemoLeaveRecord {
  final String id;
  final String employeeId;
  final String employeeName;
  final String leaveType;
  final DateTime fromDate;
  final DateTime toDate;
  final int days;
  final String reason;
  final String status; // 'Pending', 'Approved', 'Rejected'
  final DateTime appliedDate;

  const DemoLeaveRecord({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.leaveType,
    required this.fromDate,
    required this.toDate,
    required this.days,
    required this.reason,
    required this.status,
    required this.appliedDate,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'employeeId': employeeId,
      'userId': employeeId,
      'employeeName': employeeName,
      'name': employeeName,
      'leaveType': leaveType,
      'type': leaveType,
      'fromDate': fromDate.toIso8601String(),
      'toDate': toDate.toIso8601String(),
      'startDate': fromDate.toIso8601String(),
      'endDate': toDate.toIso8601String(),
      'days': days,
      'numberOfDays': days,
      'reason': reason,
      'status': status,
      'appliedDate': appliedDate.toIso8601String(),
      'createdAt': appliedDate.toIso8601String(),
    };
  }
}

class DemoLeavesData {
  static final List<DemoLeaveRecord> leaves = [
    DemoLeaveRecord(
      id: 'leave_101',
      employeeId: 'EMP013',
      employeeName: 'Divya Nair',
      leaveType: 'Casual Leave',
      fromDate: DateTime(2026, 8, 14),
      toDate: DateTime(2026, 8, 16),
      days: 3,
      reason: 'Attending family wedding ceremony in Bhopal.',
      status: 'Pending',
      appliedDate: DateTime(2026, 8, 12),
    ),
    DemoLeaveRecord(
      id: 'leave_102',
      employeeId: 'EMP005',
      employeeName: 'Rohan Gupta',
      leaveType: 'Sick Leave',
      fromDate: DateTime(2026, 8, 18),
      toDate: DateTime(2026, 8, 18),
      days: 1,
      reason: 'Scheduled dental treatment and follow-up consultation.',
      status: 'Pending',
      appliedDate: DateTime(2026, 8, 13),
    ),
    DemoLeaveRecord(
      id: 'leave_103',
      employeeId: 'EMP001',
      employeeName: 'Aarav Sharma',
      leaveType: 'Casual Leave',
      fromDate: DateTime(2026, 8, 5),
      toDate: DateTime(2026, 8, 6),
      days: 2,
      reason: 'Outstation personal visit to Ujjain.',
      status: 'Approved',
      appliedDate: DateTime(2026, 8, 1),
    ),
    DemoLeaveRecord(
      id: 'leave_104',
      employeeId: 'EMP002',
      employeeName: 'Priya Verma',
      leaveType: 'Casual Leave',
      fromDate: DateTime(2026, 7, 28),
      toDate: DateTime(2026, 7, 29),
      days: 2,
      reason: 'Attending National HR Tech Leadership Summit in Pune.',
      status: 'Approved',
      appliedDate: DateTime(2026, 7, 20),
    ),
    DemoLeaveRecord(
      id: 'leave_105',
      employeeId: 'EMP003',
      employeeName: 'Rahul Jain',
      leaveType: 'Sick Leave',
      fromDate: DateTime(2026, 7, 22),
      toDate: DateTime(2026, 7, 22),
      days: 1,
      reason: 'Recovery from acute viral fever.',
      status: 'Approved',
      appliedDate: DateTime(2026, 7, 21),
    ),
    DemoLeaveRecord(
      id: 'leave_106',
      employeeId: 'EMP006',
      employeeName: 'Vikram Mehta',
      leaveType: 'Earned Leave',
      fromDate: DateTime(2026, 7, 10),
      toDate: DateTime(2026, 7, 15),
      days: 5,
      reason: 'Annual family vacation trip to Himachal.',
      status: 'Approved',
      appliedDate: DateTime(2026, 6, 28),
    ),
    DemoLeaveRecord(
      id: 'leave_107',
      employeeId: 'EMP023',
      employeeName: 'Ishaan Kapoor',
      leaveType: 'Casual Leave',
      fromDate: DateTime(2026, 8, 1),
      toDate: DateTime(2026, 8, 2),
      days: 2,
      reason: 'Urgent home renovation works.',
      status: 'Rejected',
      appliedDate: DateTime(2026, 7, 30),
    ),
    DemoLeaveRecord(
      id: 'leave_108',
      employeeId: 'EMP004',
      employeeName: 'Ananya Patel',
      leaveType: 'Earned Leave',
      fromDate: DateTime(2026, 6, 18),
      toDate: DateTime(2026, 6, 20),
      days: 3,
      reason: 'Speaker session at India Design Track Conference.',
      status: 'Approved',
      appliedDate: DateTime(2026, 6, 5),
    ),
  ];
}
