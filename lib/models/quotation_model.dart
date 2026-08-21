import '../utils/firebase_stub.dart';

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

  factory QuotationModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data();
    return QuotationModel(
      id: doc.id,
      quotationNumber: data['quotationNumber'] ?? '',
      leadId: data['leadId'] ?? '',
      leadName: data['leadName'] ?? '',
      clientName: data['clientName'] ?? '',
      companyName: data['companyName'] ?? '',
      amount: (data['amount'] ?? 0).toDouble(),
      date: (data['date'] as Timestamp?)?.toDate() ?? DateTime.now(),
      validTill:
          (data['validTill'] as Timestamp?)?.toDate() ??
          DateTime.now().add(const Duration(days: 30)),
      description: data['description'] ?? '',
      status: data['status'] ?? 'Pending',
      assignedTo: data['assignedTo'] ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      lastUpdated: (data['lastUpdated'] as Timestamp?)?.toDate(),
      projectId: data['projectId'],
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'quotationNumber': quotationNumber,
      'leadId': leadId,
      'leadName': leadName,
      'clientName': clientName,
      'companyName': companyName,
      'amount': amount,
      'date': Timestamp.fromDate(date),
      'validTill': Timestamp.fromDate(validTill),
      'description': description,
      'status': status,
      'assignedTo': assignedTo,
      'createdAt': Timestamp.fromDate(createdAt),
      'lastUpdated': lastUpdated != null
          ? Timestamp.fromDate(lastUpdated!)
          : null,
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
