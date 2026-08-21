class HelpCenterModel {
  final String id;
  final String employeeGuide;
  final String adminGuide;
  final String? documentationLinks;
  final String? documentationPdfPath;
  final String category;
  final String? tutorialLinks;
  final String targetRole; // 'Admin', 'Employee', 'Both'
  final String createdAt;
  final String updatedAt;
  final String status;

  const HelpCenterModel({
    required this.id,
    required this.employeeGuide,
    required this.adminGuide,
    this.documentationLinks,
    this.documentationPdfPath,
    this.category = 'General',
    this.tutorialLinks,
    this.targetRole = 'Both',
    required this.createdAt,
    required this.updatedAt,
    this.status = 'Active',
  });

  factory HelpCenterModel.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now().toIso8601String();
    return HelpCenterModel(
      id: map['id'] ?? 'help_default',
      employeeGuide:
          map['employeeGuide'] ??
          'Employee Guide: Log daily attendance, submit leave requests, and view projects.',
      adminGuide:
          map['adminGuide'] ??
          'Admin Guide: Full system control, employee management, and configuration.',
      documentationLinks: map['documentationLinks'],
      documentationPdfPath: map['documentationPdfPath'],
      category: map['category'] ?? 'General',
      tutorialLinks: map['tutorialLinks'],
      targetRole: map['targetRole'] ?? 'Both',
      createdAt: map['createdAt'] ?? now,
      updatedAt: map['updatedAt'] ?? now,
      status: map['status'] ?? 'Active',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'employeeGuide': employeeGuide,
      'adminGuide': adminGuide,
      'documentationLinks': documentationLinks,
      'documentationPdfPath': documentationPdfPath,
      'category': category,
      'tutorialLinks': tutorialLinks,
      'targetRole': targetRole,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'status': status,
    };
  }

  HelpCenterModel copyWith({
    String? id,
    String? employeeGuide,
    String? adminGuide,
    String? documentationLinks,
    String? documentationPdfPath,
    String? category,
    String? tutorialLinks,
    String? targetRole,
    String? createdAt,
    String? updatedAt,
    String? status,
  }) {
    return HelpCenterModel(
      id: id ?? this.id,
      employeeGuide: employeeGuide ?? this.employeeGuide,
      adminGuide: adminGuide ?? this.adminGuide,
      documentationLinks: documentationLinks ?? this.documentationLinks,
      documentationPdfPath: documentationPdfPath ?? this.documentationPdfPath,
      category: category ?? this.category,
      tutorialLinks: tutorialLinks ?? this.tutorialLinks,
      targetRole: targetRole ?? this.targetRole,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now().toIso8601String(),
      status: status ?? this.status,
    );
  }
}
