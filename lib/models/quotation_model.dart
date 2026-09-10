
class QuotationModel {
  final String id;
  final String quotationNumber; // QT-00045
  final String leadId;
  final String leadName;
  final String clientName;
  final String companyName;
  final double amount;
  final DateTime date;
  final DateTime validTill;
  final String description;
  final String status; // 'Pending', 'Approved', 'Rejected', 'SendChanges'
  final String assignedTo;
  final DateTime createdAt;
  final DateTime? lastUpdated;
  final String? projectId;

  QuotationModel({
    required this.id,
    required this.quotationNumber,
    required this.leadId,
    required this.leadName,
    required this.clientName,
    required this.companyName,
    required this.amount,
    required this.date,
    required this.validTill,
    required this.description,
    required this.status,
    required this.assignedTo,
    required this.createdAt,
    this.lastUpdated,
    this.projectId,
  });

  factory QuotationModel.fromMap(Map<String, dynamic> data, String docId) {
    return QuotationModel(
      id: docId,
      quotationNumber: data['quotationNumber'] ?? '',
      leadId: data['leadId'] ?? '',
      leadName: data['leadName'] ?? '',
      clientName: data['clientName'] ?? '',
      companyName: data['companyName'] ?? '',
      amount: (data['amount'] ?? 0).toDouble(),
      date: data['date'] != null 
          ? DateTime.tryParse(data['date'].toString()) ?? DateTime.now()
          : DateTime.now(),
      validTill: data['validTill'] != null
          ? DateTime.tryParse(data['validTill'].toString()) ?? DateTime.now().add(const Duration(days: 30))
          : DateTime.now().add(const Duration(days: 30)),
      description: data['description'] ?? '',
      status: data['status'] ?? 'Pending',
      assignedTo: data['assignedTo'] ?? '',
      createdAt: data['createdAt'] != null
          ? DateTime.tryParse(data['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
      lastUpdated: data['lastUpdated'] != null
          ? DateTime.tryParse(data['lastUpdated'].toString())
          : null,
      projectId: data['projectId'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'quotationNumber': quotationNumber,
      'leadId': leadId,
      'leadName': leadName,
      'clientName': clientName,
      'companyName': companyName,
      'amount': amount,
      'date': date.toIso8601String(),
      'validTill': validTill.toIso8601String(),
      'description': description,
      'status': status,
      'assignedTo': assignedTo,
      'createdAt': createdAt.toIso8601String(),
      'lastUpdated': lastUpdated?.toIso8601String(),
      'projectId': projectId,
    };
  }

  QuotationModel copyWith({
    String? status,
    String? projectId,
    DateTime? lastUpdated,
  }) {
    return QuotationModel(
      id: id,
      quotationNumber: quotationNumber,
      leadId: leadId,
      leadName: leadName,
      clientName: clientName,
      companyName: companyName,
      amount: amount,
      date: date,
      validTill: validTill,
      description: description,
      status: status ?? this.status,
      assignedTo: assignedTo,
      createdAt: createdAt,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      projectId: projectId ?? this.projectId,
    );
  }
}
