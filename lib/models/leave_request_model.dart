class LeaveRequestModel {
  final int id;
  final String employeeId;
  final String employeeName;
  final String leaveType;
  final DateTime fromDate;
  final DateTime toDate;
  final double totalDays;
  final String reason;
  final String status;
  final DateTime appliedOn;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final String? rejectionReason;

  LeaveRequestModel({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.leaveType,
    required this.fromDate,
    required this.toDate,
    required this.totalDays,
    required this.reason,
    required this.status,
    required this.appliedOn,
    this.reviewedBy,
    this.reviewedAt,
    this.rejectionReason,
  });

  factory LeaveRequestModel.fromJson(Map<String, dynamic> json) {
    return LeaveRequestModel(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id'].toString()) ?? 0,
      employeeId: json['employee_id']?.toString() ?? json['employeeId']?.toString() ?? '',
      employeeName: json['employee_name']?.toString() ?? json['employeeName']?.toString() ?? 'Employee',
      leaveType: json['leave_type']?.toString() ?? json['leaveType']?.toString() ?? 'Leave',
      fromDate: json['from_date'] != null
          ? (DateTime.tryParse(json['from_date'].toString()) ?? DateTime.now())
          : (json['fromDate'] != null ? (DateTime.tryParse(json['fromDate'].toString()) ?? DateTime.now()) : DateTime.now()),
      toDate: json['to_date'] != null
          ? (DateTime.tryParse(json['to_date'].toString()) ?? DateTime.now())
          : (json['toDate'] != null ? (DateTime.tryParse(json['toDate'].toString()) ?? DateTime.now()) : DateTime.now()),
      totalDays: (json['total_days'] as num?)?.toDouble() ?? (json['totalDays'] as num?)?.toDouble() ?? 1.0,
      reason: json['reason']?.toString() ?? '',
      status: json['status']?.toString() ?? 'Pending',
      appliedOn: json['applied_on'] != null
          ? (DateTime.tryParse(json['applied_on'].toString()) ?? DateTime.now())
          : (json['appliedOn'] != null ? (DateTime.tryParse(json['appliedOn'].toString()) ?? DateTime.now()) : DateTime.now()),
      reviewedBy: json['reviewed_by']?.toString() ?? json['reviewedBy']?.toString(),
      reviewedAt: json['reviewed_at'] != null
          ? DateTime.tryParse(json['reviewed_at'].toString())
          : (json['reviewedAt'] != null ? DateTime.tryParse(json['reviewedAt'].toString()) : null),
      rejectionReason: json['rejection_reason']?.toString() ?? json['rejectionReason']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'employee_id': employeeId,
      'employee_name': employeeName,
      'leave_type': leaveType,
      'from_date': fromDate.toIso8601String(),
      'to_date': toDate.toIso8601String(),
      'total_days': totalDays,
      'reason': reason,
      'status': status,
      'applied_on': appliedOn.toIso8601String(),
      'reviewed_by': reviewedBy,
      'reviewed_at': reviewedAt?.toIso8601String(),
      'rejection_reason': rejectionReason,
    };
  }

  LeaveRequestModel copyWith({
    int? id,
    String? employeeId,
    String? employeeName,
    String? leaveType,
    DateTime? fromDate,
    DateTime? toDate,
    double? totalDays,
    String? reason,
    String? status,
    DateTime? appliedOn,
    String? reviewedBy,
    DateTime? reviewedAt,
    String? rejectionReason,
  }) {
    return LeaveRequestModel(
      id: id ?? this.id,
      employeeId: employeeId ?? this.employeeId,
      employeeName: employeeName ?? this.employeeName,
      leaveType: leaveType ?? this.leaveType,
      fromDate: fromDate ?? this.fromDate,
      toDate: toDate ?? this.toDate,
      totalDays: totalDays ?? this.totalDays,
      reason: reason ?? this.reason,
      status: status ?? this.status,
      appliedOn: appliedOn ?? this.appliedOn,
      reviewedBy: reviewedBy ?? this.reviewedBy,
      reviewedAt: reviewedAt ?? this.reviewedAt,
      rejectionReason: rejectionReason ?? this.rejectionReason,
    );
  }
}
