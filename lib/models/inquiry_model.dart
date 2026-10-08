// Lead follow-up model
class LeadFollowup {
  final int id;
  final int inquiryId;
  final String note;
  final DateTime? followupDate;
  final String followupType; // Call, WhatsApp, Email, Meeting, Other
  final bool isCompleted;
  final DateTime createdAt;

  LeadFollowup({
    required this.id,
    required this.inquiryId,
    required this.note,
    this.followupDate,
    this.followupType = 'Call',
    this.isCompleted = false,
    required this.createdAt,
  });

  factory LeadFollowup.fromJson(Map<String, dynamic> json) {
    return LeadFollowup(
      id: json['id'] as int,
      inquiryId: json['inquiry_id'] as int,
      note: json['note'] as String? ?? '',
      followupDate: json['followup_date'] != null
          ? DateTime.tryParse(json['followup_date'].toString())
          : null,
      followupType: json['followup_type'] as String? ?? 'Call',
      isCompleted: json['is_completed'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now(),
    );
  }
}

// Lead payment model
class LeadPayment {
  final int id;
  final int inquiryId;
  final double amount;
  final String? method;
  final String? reference;
  final String paymentStatus;
  final DateTime createdAt;

  LeadPayment({
    required this.id,
    required this.inquiryId,
    required this.amount,
    this.method,
    this.reference,
    required this.paymentStatus,
    required this.createdAt,
  });

  factory LeadPayment.fromJson(Map<String, dynamic> json) {
    return LeadPayment(
      id: json['id'] as int,
      inquiryId: json['inquiry_id'] as int,
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      method: json['method'] as String?,
      reference: json['reference'] as String?,
      paymentStatus: json['payment_status'] as String? ?? 'Received',
      createdAt: DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now(),
    );
  }
}

// WhatsApp message model
class LeadWhatsAppMessage {
  final int id;
  final int inquiryId;
  final String messageTemplate;
  final String? attachmentUrl;
  final String? attachmentName;
  final DateTime createdAt;

  LeadWhatsAppMessage({
    required this.id,
    required this.inquiryId,
    required this.messageTemplate,
    this.attachmentUrl,
    this.attachmentName,
    required this.createdAt,
  });

  factory LeadWhatsAppMessage.fromJson(Map<String, dynamic> json) {
    return LeadWhatsAppMessage(
      id: json['id'] as int,
      inquiryId: json['inquiry_id'] as int,
      messageTemplate: json['message_template'] as String? ?? '',
      attachmentUrl: json['attachment_url'] as String?,
      attachmentName: json['attachment_name'] as String?,
      createdAt: DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now(),
    );
  }
}

// Lead contact model
class LeadContact {
  final int id;
  final int leadId;
  final String? contactName;
  final String phoneNumber;
  final String contactType;
  final bool isPrimary;
  final DateTime createdAt;

  LeadContact({
    required this.id,
    required this.leadId,
    this.contactName,
    required this.phoneNumber,
    this.contactType = 'Phone',
    this.isPrimary = false,
    required this.createdAt,
  });

  factory LeadContact.fromJson(Map<String, dynamic> json) {
    return LeadContact(
      id: (json['id'] as num?)?.toInt() ?? 0,
      leadId: (json['lead_id'] as num?)?.toInt() ?? 0,
      contactName: json['contact_name'] as String?,
      phoneNumber: json['phone_number'] as String? ?? json['phone'] as String? ?? '',
      contactType: json['contact_type'] as String? ?? 'Phone',
      isPrimary: json['is_primary'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'contact_name': contactName,
      'phone_number': phoneNumber,
      'contact_type': contactType,
      'is_primary': isPrimary,
    };
  }
}

// Lead / Inquiry model (PostgreSQL-backed)
class InquiryModel {
  final String id;
  final String clientName;
  final String companyName;
  final String clientPhone;
  final String clientEmail;
  final String projectName;  // maps to: subject
  final String details;      // maps to: message
  final String status;       // New, Contacted, Requirement, Follow-up, Confirmed, Converted, Lost
  final String priority;     // Low, Medium, High, Urgent
  final String handlerType;   // ADMIN or EMPLOYEE
  final String? requirements;
  final double budget;
  final DateTime? expectedDelivery;
  final DateTime? nextFollowup;
  final String? notes;
  final String? assignedEmployeeId;
  final String? assignedEmployeeName;
  final String? assignedBy;
  final String? assignmentNote;
  final String? avatarId;    // e.g. avatar_01 .. avatar_12
  final String? source;      // Website, WhatsApp, Instagram, Facebook, Referral, Phone Call, Walk-in, Other
  final String temperature;  // Hot, Warm, Cold
  final String? requirementType; // New Project, Existing Project, Maintenance / Support, Upgrade / Modification, Consultation, Other
  final DateTime? expectedDecisionDate;
  final String? preferredContactMethod; // WhatsApp, Phone, Email
  final String? lostReason;
  final String? createdBy;
  final String? projectId;   // Linked Project ID if converted
  final bool isVisibleToEmployee;
  final DateTime? archivedAt;
  final String? conversionStatus; // PENDING, APPROVED, REJECTED
  final String? conversionNotes;
  final String? conversionRequestedBy;
  final DateTime? conversionRequestedAt;
  final String? conversionRejectionReason;
  final double quotedBudget;
  final DateTime createdAt;
  final DateTime? updatedAt;

  // Lazily-loaded detail lists (fetched separately)
  final List<LeadFollowup> followUps;
  final List<LeadPayment> payments;
  final List<LeadContact> contacts;
  final LeadWhatsAppMessage? whatsAppMessage;

  InquiryModel({
    required this.id,
    required this.clientName,
    this.companyName = '',
    required this.clientPhone,
    required this.clientEmail,
    this.projectName = '',
    required this.details,
    required this.status,
    this.priority = 'Medium',
    this.handlerType = 'ADMIN',
    this.requirements,
    this.budget = 0.0,
    this.expectedDelivery,
    this.nextFollowup,
    this.notes,
    this.assignedEmployeeId,
    this.assignedEmployeeName,
    this.assignedBy,
    this.assignmentNote,
    this.avatarId,
    this.source,
    this.temperature = 'Warm',
    this.requirementType,
    this.expectedDecisionDate,
    this.preferredContactMethod,
    this.lostReason,
    this.createdBy,
    this.projectId,
    this.isVisibleToEmployee = true,
    this.archivedAt,
    this.conversionStatus,
    this.conversionNotes,
    this.conversionRequestedBy,
    this.conversionRequestedAt,
    this.conversionRejectionReason,
    this.quotedBudget = 0.0,
    required this.createdAt,
    this.updatedAt,
    this.followUps = const [],
    this.payments = const [],
    this.contacts = const [],
    this.whatsAppMessage,
  });

  factory InquiryModel.fromApi(Map<String, dynamic> data) {
    List<LeadContact> contactList = [];
    if (data['contacts'] is List) {
      contactList = (data['contacts'] as List).map((c) => LeadContact.fromJson(c)).toList();
    }

    return InquiryModel(
      id: data['id']?.toString() ?? '',
      clientName: data['customer_name']?.toString() ?? data['client_name']?.toString() ?? '',
      companyName: data['company_name']?.toString() ?? '',
      clientPhone: data['phone']?.toString() ?? data['client_phone']?.toString() ?? '',
      clientEmail: data['email']?.toString() ?? data['client_email']?.toString() ?? '',
      projectName: data['subject']?.toString() ?? data['project_name']?.toString() ?? '',
      details: data['message']?.toString() ?? '',
      status: data['status']?.toString() ?? 'New',
      priority: data['priority']?.toString() ?? 'Medium',
      handlerType: data['handler_type']?.toString() ?? (data['assigned_employee_id'] != null ? 'EMPLOYEE' : 'ADMIN'),
      requirements: data['requirements']?.toString(),
      budget: (data['budget'] as num?)?.toDouble() ?? 0.0,
      expectedDelivery: data['expected_delivery'] != null
          ? DateTime.tryParse(data['expected_delivery'].toString())
          : null,
      nextFollowup: data['next_followup'] != null
          ? DateTime.tryParse(data['next_followup'].toString())
          : null,
      notes: data['notes']?.toString(),
      assignedEmployeeId: data['assigned_employee_id']?.toString(),
      assignedEmployeeName: data['assigned_employee_name']?.toString(),
      assignedBy: data['assigned_by']?.toString(),
      assignmentNote: data['assignment_note']?.toString(),
      avatarId: data['avatar_id']?.toString(),
      source: data['source']?.toString(),
      temperature: data['temperature']?.toString() ?? 'Warm',
      requirementType: data['requirement_type']?.toString(),
      expectedDecisionDate: data['expected_decision_date'] != null
          ? DateTime.tryParse(data['expected_decision_date'].toString())
          : null,
      preferredContactMethod: data['preferred_contact_method']?.toString(),
      lostReason: data['lost_reason']?.toString(),
      createdBy: data['created_by']?.toString(),
      projectId: data['project_id']?.toString(),
      isVisibleToEmployee: data['is_visible_to_employee'] is bool ? data['is_visible_to_employee'] as bool : true,
      archivedAt: data['archived_at'] != null
          ? DateTime.tryParse(data['archived_at'].toString())
          : null,
      conversionStatus: data['conversion_status']?.toString(),
      conversionNotes: data['conversion_notes']?.toString(),
      conversionRequestedBy: data['conversion_requested_by']?.toString(),
      conversionRequestedAt: data['conversion_requested_at'] != null
          ? DateTime.tryParse(data['conversion_requested_at'].toString())
          : null,
      conversionRejectionReason: data['conversion_rejection_reason']?.toString(),
      quotedBudget: (data['quoted_budget'] as num?)?.toDouble() ?? 0.0,
      createdAt: DateTime.tryParse(data['created_at']?.toString() ?? '') ?? DateTime.now(),
      updatedAt: data['updated_at'] != null
          ? DateTime.tryParse(data['updated_at'].toString())
          : null,
      contacts: contactList,
    );
  }

  factory InquiryModel.fromMap(Map<String, dynamic> data, String documentId) {
    return InquiryModel.fromApi({...data, 'id': documentId});
  }

  InquiryModel copyWith({
    String? id,
    String? clientName,
    String? companyName,
    String? clientPhone,
    String? clientEmail,
    String? projectName,
    String? details,
    String? status,
    String? priority,
    String? handlerType,
    String? requirements,
    double? budget,
    DateTime? expectedDelivery,
    DateTime? nextFollowup,
    String? notes,
    String? assignedEmployeeId,
    String? assignedEmployeeName,
    String? assignedBy,
    String? assignmentNote,
    String? avatarId,
    String? source,
    String? temperature,
    String? requirementType,
    DateTime? expectedDecisionDate,
    String? preferredContactMethod,
    String? lostReason,
    String? createdBy,
    String? projectId,
    bool? isVisibleToEmployee,
    DateTime? archivedAt,
    String? conversionStatus,
    String? conversionNotes,
    String? conversionRequestedBy,
    DateTime? conversionRequestedAt,
    String? conversionRejectionReason,
    double? quotedBudget,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<LeadFollowup>? followUps,
    List<LeadPayment>? payments,
    List<LeadContact>? contacts,
    LeadWhatsAppMessage? whatsAppMessage,
  }) {
    return InquiryModel(
      id: id ?? this.id,
      clientName: clientName ?? this.clientName,
      companyName: companyName ?? this.companyName,
      clientPhone: clientPhone ?? this.clientPhone,
      clientEmail: clientEmail ?? this.clientEmail,
      projectName: projectName ?? this.projectName,
      details: details ?? this.details,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      handlerType: handlerType ?? this.handlerType,
      requirements: requirements ?? this.requirements,
      budget: budget ?? this.budget,
      expectedDelivery: expectedDelivery ?? this.expectedDelivery,
      nextFollowup: nextFollowup ?? this.nextFollowup,
      notes: notes ?? this.notes,
      assignedEmployeeId: assignedEmployeeId ?? this.assignedEmployeeId,
      assignedEmployeeName: assignedEmployeeName ?? this.assignedEmployeeName,
      assignedBy: assignedBy ?? this.assignedBy,
      assignmentNote: assignmentNote ?? this.assignmentNote,
      avatarId: avatarId ?? this.avatarId,
      source: source ?? this.source,
      temperature: temperature ?? this.temperature,
      requirementType: requirementType ?? this.requirementType,
      expectedDecisionDate: expectedDecisionDate ?? this.expectedDecisionDate,
      preferredContactMethod: preferredContactMethod ?? this.preferredContactMethod,
      lostReason: lostReason ?? this.lostReason,
      createdBy: createdBy ?? this.createdBy,
      projectId: projectId ?? this.projectId,
      isVisibleToEmployee: isVisibleToEmployee ?? this.isVisibleToEmployee,
      archivedAt: archivedAt ?? this.archivedAt,
      conversionStatus: conversionStatus ?? this.conversionStatus,
      conversionNotes: conversionNotes ?? this.conversionNotes,
      conversionRequestedBy: conversionRequestedBy ?? this.conversionRequestedBy,
      conversionRequestedAt: conversionRequestedAt ?? this.conversionRequestedAt,
      conversionRejectionReason: conversionRejectionReason ?? this.conversionRejectionReason,
      quotedBudget: quotedBudget ?? this.quotedBudget,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      followUps: followUps ?? this.followUps,
      payments: payments ?? this.payments,
      contacts: contacts ?? this.contacts,
      whatsAppMessage: whatsAppMessage ?? this.whatsAppMessage,
    );
  }

  Map<String, dynamic> toCreateJson({List<String>? extraPhones}) {
    return {
      'customer_name': clientName,
      'company_name': companyName,
      'phone': clientPhone,
      'email': clientEmail,
      'subject': projectName.isNotEmpty ? projectName : (details.isNotEmpty ? details : 'New Project'),
      'message': details,
      'status': 'New', // Auto-default
      'priority': priority,
      'handler_type': handlerType,
      'requirements': requirements,
      'budget': budget,
      'expected_delivery': expectedDelivery?.toIso8601String(),
      'next_followup': nextFollowup?.toIso8601String(),
      'notes': notes,
      'assigned_employee_id': assignedEmployeeId,
      'assigned_employee_name': assignedEmployeeName,
      'assigned_by': assignedBy,
      'assignment_note': assignmentNote,
      'avatar_id': avatarId,
      'source': source,
      'temperature': temperature,
      'requirement_type': requirementType,
      'expected_decision_date': expectedDecisionDate?.toIso8601String(),
      'preferred_contact_method': preferredContactMethod,
      'lost_reason': lostReason,
      'is_visible_to_employee': isVisibleToEmployee,
      'created_by': createdBy,
      'project_id': projectId != null ? int.tryParse(projectId!) : null,
      if (extraPhones != null && extraPhones.isNotEmpty) 'extra_phones': extraPhones,
    };
  }

  Map<String, dynamic> toUpdateJson() {
    return {
      'customer_name': clientName,
      'company_name': companyName,
      'phone': clientPhone,
      'email': clientEmail,
      'subject': projectName,
      'message': details,
      'status': status,
      'priority': priority,
      'handler_type': handlerType,
      'requirements': requirements,
      'budget': budget,
      'expected_delivery': expectedDelivery?.toIso8601String(),
      'next_followup': nextFollowup?.toIso8601String(),
      'notes': notes,
      'assigned_employee_id': assignedEmployeeId,
      'assigned_employee_name': assignedEmployeeName,
      'assigned_by': assignedBy,
      'assignment_note': assignmentNote,
      'avatar_id': avatarId,
      'source': source,
      'temperature': temperature,
      'requirement_type': requirementType,
      'expected_decision_date': expectedDecisionDate?.toIso8601String(),
      'preferred_contact_method': preferredContactMethod,
      'lost_reason': lostReason,
      'created_by': createdBy,
      'project_id': projectId != null ? int.tryParse(projectId!) : null,
    };
  }

  // Deterministic initials from name (PJ, RS, etc.)
  String get initials {
    final name = clientName.trim();
    if (name.isEmpty) return '?';
    final parts = name.split(RegExp(r'\s+'));
    if (parts.length > 1 && parts[1].isNotEmpty) {
      return (parts[0][0] + parts[1][0]).toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }

  bool get isHot => temperature.toLowerCase() == 'hot';
  bool get isWarm => temperature.toLowerCase() == 'warm';
  bool get isCold => temperature.toLowerCase() == 'cold';

  String get temperatureEmoji {
    if (isHot) return '🔥';
    if (isCold) return '❄';
    return '🌤';
  }

  bool get isFollowUpOverdue =>
      nextFollowup != null && nextFollowup!.isBefore(DateTime.now());
}
