class SupportSettingsModel {
  final String id;
  final String supportEmail;
  final String supportPhone;
  final String workingHours;
  final String departments;
  final String ticketCategories;
  final String priorityLevels;
  final String? autoReplyMessage;
  final String createdAt;
  final String updatedAt;
  final String status;

  const SupportSettingsModel({
    required this.id,
    required this.supportEmail,
    required this.supportPhone,
    required this.workingHours,
    required this.departments,
    required this.ticketCategories,
    required this.priorityLevels,
    this.autoReplyMessage,
    required this.createdAt,
    required this.updatedAt,
    this.status = 'Active',
  });

  factory SupportSettingsModel.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now().toIso8601String();
    return SupportSettingsModel(
      id: map['id'] ?? 'supp_default',
      supportEmail: map['supportEmail'] ?? 'support@apexdesk.io',
      supportPhone: map['supportPhone'] ?? '+1 (800) 555-0199',
      workingHours: map['workingHours'] ?? 'Mon - Fri: 09:00 AM - 06:00 PM EST',
      departments:
          map['departments'] ??
          'Engineering, Accounting, HR, Operations, Sales',
      ticketCategories:
          map['ticketCategories'] ??
          'Technical Issue, Account Access, Payroll, Feature Request',
      priorityLevels: map['priorityLevels'] ?? 'Low, Medium, High, Critical',
      autoReplyMessage:
          map['autoReplyMessage'] ??
          'Thank you for reaching out! We will respond within 2 business hours.',
      createdAt: map['createdAt'] ?? now,
      updatedAt: map['updatedAt'] ?? now,
      status: map['status'] ?? 'Active',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'supportEmail': supportEmail,
      'supportPhone': supportPhone,
      'workingHours': workingHours,
      'departments': departments,
      'ticketCategories': ticketCategories,
      'priorityLevels': priorityLevels,
      'autoReplyMessage': autoReplyMessage,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'status': status,
    };
  }

  SupportSettingsModel copyWith({
    String? id,
    String? supportEmail,
    String? supportPhone,
    String? workingHours,
    String? departments,
    String? ticketCategories,
    String? priorityLevels,
    String? autoReplyMessage,
    String? createdAt,
    String? updatedAt,
    String? status,
  }) {
    return SupportSettingsModel(
      id: id ?? this.id,
      supportEmail: supportEmail ?? this.supportEmail,
      supportPhone: supportPhone ?? this.supportPhone,
      workingHours: workingHours ?? this.workingHours,
      departments: departments ?? this.departments,
      ticketCategories: ticketCategories ?? this.ticketCategories,
      priorityLevels: priorityLevels ?? this.priorityLevels,
      autoReplyMessage: autoReplyMessage ?? this.autoReplyMessage,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now().toIso8601String(),
      status: status ?? this.status,
    );
  }
}
