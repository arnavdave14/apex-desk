class DemoDocument {
  final String id;
  final String title;
  final String category; // 'General', 'Company Policies', 'Payslips', 'Offer & ID', 'Tax & Forms'
  final String? projectId;
  final String? projectName;
  final String uploadedBy;
  final String uploadedById;
  final String fileSize;
  final DateTime uploadedAt;
  final String fileUrl;

  const DemoDocument({
    required this.id,
    required this.title,
    required this.category,
    this.projectId,
    this.projectName,
    required this.uploadedBy,
    required this.uploadedById,
    required this.fileSize,
    required this.uploadedAt,
    this.fileUrl = 'assets/docs/sample.pdf',
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'name': title,
      'fileName': title,
      'category': category,
      'projectId': projectId ?? '',
      'projectName': projectName ?? '',
      'uploadedBy': uploadedBy,
      'uploadedById': uploadedById,
      'fileSize': fileSize,
      'fileUrl': fileUrl,
      'uploadedAt': uploadedAt.toIso8601String(),
      'createdAt': uploadedAt.toIso8601String(),
    };
  }
}

class DemoDocumentsData {
  static final List<DemoDocument> documents = [
    DemoDocument(
      id: 'doc_001',
      title: 'ApexDesk Employee Handbook 2026.pdf',
      category: 'Company Policies',
      uploadedBy: 'Priya Verma (HR)',
      uploadedById: 'EMP002',
      fileSize: '2.4 MB',
      uploadedAt: DateTime(2026, 1, 15),
    ),
    DemoDocument(
      id: 'doc_002',
      title: 'Leave & Attendance Policy Guidelines v3.2.pdf',
      category: 'Company Policies',
      uploadedBy: 'Priya Verma (HR)',
      uploadedById: 'EMP002',
      fileSize: '1.1 MB',
      uploadedAt: DateTime(2026, 2, 1),
    ),
    DemoDocument(
      id: 'doc_003',
      title: 'Information Security & Code of Conduct Agreement.pdf',
      category: 'Company Policies',
      uploadedBy: 'Vikram Mehta (DevOps)',
      uploadedById: 'EMP006',
      fileSize: '1.8 MB',
      uploadedAt: DateTime(2026, 1, 10),
    ),
    DemoDocument(
      id: 'doc_004',
      title: 'Salary Slip - July 2026 (Aarav Sharma).pdf',
      category: 'Payslips',
      uploadedBy: 'Pooja Singh (Finance)',
      uploadedById: 'EMP009',
      fileSize: '420 KB',
      uploadedAt: DateTime(2026, 8, 1),
    ),
    DemoDocument(
      id: 'doc_005',
      title: 'Salary Slip - June 2026 (Aarav Sharma).pdf',
      category: 'Payslips',
      uploadedBy: 'Pooja Singh (Finance)',
      uploadedById: 'EMP009',
      fileSize: '415 KB',
      uploadedAt: DateTime(2026, 7, 1),
    ),
    DemoDocument(
      id: 'doc_006',
      title: 'Form 16 Tax Computation Sheet - FY 2025-26.pdf',
      category: 'Tax & Forms',
      uploadedBy: 'Pooja Singh (Finance)',
      uploadedById: 'EMP009',
      fileSize: '850 KB',
      uploadedAt: DateTime(2026, 6, 15),
    ),
    DemoDocument(
      id: 'doc_007',
      title: 'Group Health Insurance Card & Coverage Booklet.pdf',
      category: 'General',
      uploadedBy: 'Priya Verma (HR)',
      uploadedById: 'EMP002',
      fileSize: '3.2 MB',
      uploadedAt: DateTime(2026, 3, 10),
    ),
    DemoDocument(
      id: 'doc_008',
      title: 'Appointment Letter & Non-Disclosure Agreement (NDA).pdf',
      category: 'Offer & ID',
      uploadedBy: 'Aarav Sharma',
      uploadedById: 'EMP001',
      fileSize: '1.5 MB',
      uploadedAt: DateTime(2023, 4, 15),
    ),
    DemoDocument(
      id: 'doc_009',
      title: 'ApexDesk Architecture Blueprint & SQLite Schema.pdf',
      category: 'General',
      projectId: 'proj_001',
      projectName: 'ApexDesk Office Suite',
      uploadedBy: 'Aarav Sharma',
      uploadedById: 'EMP001',
      fileSize: '4.8 MB',
      uploadedAt: DateTime(2026, 6, 10),
    ),
    DemoDocument(
      id: 'doc_010',
      title: 'ZKTeco Hardware Communication Protocol Specs.pdf',
      category: 'General',
      projectId: 'proj_002',
      projectName: 'Biometric Attendance & Access Control',
      uploadedBy: 'Aarav Sharma',
      uploadedById: 'EMP001',
      fileSize: '2.1 MB',
      uploadedAt: DateTime(2026, 7, 5),
    ),
  ];
}
