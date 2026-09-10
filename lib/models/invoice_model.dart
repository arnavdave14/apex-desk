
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

  factory InvoiceModel.fromMap(Map<String, dynamic> data, String docId) {
    return InvoiceModel(
      id: docId,
      invoiceNumber: data['invoiceNumber'] ?? '',
      leadId: data['leadId'] ?? '',
      leadName: data['leadName'] ?? '',
      clientName: data['clientName'] ?? '',
      companyName: data['companyName'] ?? '',
      amount: (data['amount'] ?? 0).toDouble(),
      status: data['status'] ?? 'Pending',
      invoiceDate: data['invoiceDate'] != null 
          ? DateTime.tryParse(data['invoiceDate'].toString()) ?? DateTime.now() 
          : DateTime.now(),
      dueDate: data['dueDate'] != null 
          ? DateTime.tryParse(data['dueDate'].toString()) ?? DateTime.now().add(const Duration(days: 30))
          : DateTime.now().add(const Duration(days: 30)),
      projectId: data['projectId'],
      createdAt: data['createdAt'] != null 
          ? DateTime.tryParse(data['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'invoiceNumber': invoiceNumber,
      'leadId': leadId,
      'leadName': leadName,
      'clientName': clientName,
      'companyName': companyName,
      'amount': amount,
      'status': status,
      'invoiceDate': invoiceDate.toIso8601String(),
      'dueDate': dueDate.toIso8601String(),
      'projectId': projectId,
      'createdAt': createdAt.toIso8601String(),
    };
  }
}
