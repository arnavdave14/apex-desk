import '../utils/firebase_stub.dart';

class InvoiceModel {
  final String id;
  final String invoiceNumber; // INV-00045
  final String leadId;
  final String leadName;
  final String clientName;
  final String companyName;
  final double amount;
  final String status; // 'Sent', 'Paid', 'Pending', 'Overdue', 'Quotation'
  final DateTime invoiceDate;
  final DateTime dueDate;
  final String? projectId;
  final DateTime createdAt;

  InvoiceModel({
    required this.id,
    required this.invoiceNumber,
    required this.leadId,
    required this.leadName,
    required this.clientName,
    required this.companyName,
    required this.amount,
    required this.status,
    required this.invoiceDate,
    required this.dueDate,
    this.projectId,
    required this.createdAt,
  });

  factory InvoiceModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data();
    return InvoiceModel(
      id: doc.id,
      invoiceNumber: data['invoiceNumber'] ?? '',
      leadId: data['leadId'] ?? '',
      leadName: data['leadName'] ?? '',
      clientName: data['clientName'] ?? '',
      companyName: data['companyName'] ?? '',
      amount: (data['amount'] ?? 0).toDouble(),
      status: data['status'] ?? 'Pending',
      invoiceDate:
          (data['invoiceDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      dueDate:
          (data['dueDate'] as Timestamp?)?.toDate() ??
          DateTime.now().add(const Duration(days: 30)),
      projectId: data['projectId'],
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'invoiceNumber': invoiceNumber,
      'leadId': leadId,
      'leadName': leadName,
      'clientName': clientName,
      'companyName': companyName,
      'amount': amount,
      'status': status,
      'invoiceDate': Timestamp.fromDate(invoiceDate),
      'dueDate': Timestamp.fromDate(dueDate),
      'projectId': projectId,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
