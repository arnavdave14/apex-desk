// Lead follow-up model
class LeadFollowup {
  final int id;
  final int inquiryId;
  final String note;
  final DateTime? followupDate;
  final DateTime createdAt;

  LeadFollowup({
    required this.id,
    required this.inquiryId,
    required this.note,
    this.followupDate,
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
  final String clientPhone;
  final String clientEmail;
  final String projectName;  // maps to: subject
  final String details;      // maps to: message
  final String status;       // New, Contacted, Follow Up, Confirmed, Lost
  final String? requirements;
  final String? assignedEmployeeId;
  final String? assignedEmployeeName;
  final String? avatarId;    // e.g. avatar_01 .. avatar_12
  final String? source;      // Website, Referral, Cold Call, Social Media, etc.
  final String? projectId;   // Linked Project ID if converted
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
    required this.clientPhone,
    required this.clientEmail,
    this.projectName = '',
    required this.details,
    required this.status,
    this.requirements,
    this.assignedEmployeeId,
    this.assignedEmployeeName,
    this.avatarId,
    this.source,
    this.projectId,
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
      clientPhone: data['phone']?.toString() ?? data['client_phone']?.toString() ?? '',
      clientEmail: data['email']?.toString() ?? data['client_email']?.toString() ?? '',
      projectName: data['subject']?.toString() ?? data['project_name']?.toString() ?? '',
      details: data['message']?.toString() ?? data['subject']?.toString() ?? '',
      status: data['status']?.toString() ?? 'New',
      requirements: data['requirements']?.toString(),
      assignedEmployeeId: data['assigned_employee_id']?.toString(),
      assignedEmployeeName: data['assigned_employee_name']?.toString(),
      avatarId: data['avatar_id']?.toString(),
      source: data['source']?.toString(),
      projectId: data['project_id']?.toString(),
      createdAt: DateTime.tryParse(data['created_at']?.toString() ?? '') ?? DateTime.now(),
      updatedAt: data['updated_at'] != null
          ? DateTime.tryParse(data['updated_at'].toString())
          : null,
      contacts: contactList,
    );
  }

  // Backward compat alias used by existing code
  factory InquiryModel.fromMap(Map<String, dynamic> data, String documentId) {
    return InquiryModel.fromApi({...data, 'id': documentId});
  }

  InquiryModel copyWith({
    String? id,
    String? clientName,
    String? clientPhone,
    String? clientEmail,
    String? projectName,
    String? details,
    String? status,
    String? requirements,
    String? assignedEmployeeId,
    String? assignedEmployeeName,
    String? avatarId,
    String? source,
    String? projectId,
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
      clientPhone: clientPhone ?? this.clientPhone,
      clientEmail: clientEmail ?? this.clientEmail,
      projectName: projectName ?? this.projectName,
      details: details ?? this.details,
      status: status ?? this.status,
      requirements: requirements ?? this.requirements,
      assignedEmployeeId: assignedEmployeeId ?? this.assignedEmployeeId,
      assignedEmployeeName: assignedEmployeeName ?? this.assignedEmployeeName,
      avatarId: avatarId ?? this.avatarId,
      source: source ?? this.source,
      projectId: projectId ?? this.projectId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      followUps: followUps ?? this.followUps,
      payments: payments ?? this.payments,
      contacts: contacts ?? this.contacts,
      whatsAppMessage: whatsAppMessage ?? this.whatsAppMessage,
    );
  }

  Map<String, dynamic> toCreateJson() {
    return {
      'customer_name': clientName,
      'phone': clientPhone,
      'email': clientEmail,
      'subject': projectName.isNotEmpty ? projectName : (details.isNotEmpty ? details : 'New Project'),
      'message': details,
      'status': status,
      'requirements': requirements,
      'assigned_employee_id': assignedEmployeeId,
      'assigned_employee_name': assignedEmployeeName,
      'avatar_id': avatarId,
      'source': source,
      'project_id': projectId != null ? int.tryParse(projectId!) : null,
    };
  }

  Map<String, dynamic> toUpdateJson() {
    return {
      'customer_name': clientName,
      'phone': clientPhone,
      'email': clientEmail,
      'subject': projectName,
      'message': details,
      'status': status,
      'requirements': requirements,
      'assigned_employee_id': assignedEmployeeId,
      'assigned_employee_name': assignedEmployeeName,
      'avatar_id': avatarId,
      'source': source,
      'project_id': projectId != null ? int.tryParse(projectId!) : null,
    };
  }

  // Deterministic initials from name
  String get initials {
    final name = clientName.trim();
    if (name.isEmpty) return '?';
    final parts = name.split(RegExp(r'\s+'));
    if (parts.length > 1 && parts[1].isNotEmpty) {
      return (parts[0][0] + parts[1][0]).toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }
}
