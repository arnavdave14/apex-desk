
class PaymentHistoryEntry {
  final DateTime date;
  final double amount;
  final String method; // 'Bank Transfer', 'Cash', 'Cheque', 'UPI'
  final String? note;

  PaymentHistoryEntry({
    required this.date,
    required this.amount,
    required this.method,
    this.note,
  });

  factory PaymentHistoryEntry.fromMap(Map<String, dynamic> map) {
    return PaymentHistoryEntry(
      date: map['date'] != null 
          ? DateTime.tryParse(map['date'].toString()) ?? DateTime.now()
          : DateTime.now(),
      amount: (map['amount'] ?? 0).toDouble(),
      method: map['method'] ?? 'Bank Transfer',
      note: map['note'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'date': date.toIso8601String(),
      'amount': amount,
      'method': method,
      'note': note,
    };
  }
}

class PaymentModel {
  final String id;
  final String invoiceNumber;
  final String invoiceId;
  final String leadId;
  final String clientName;
  final String companyName;
  final double totalAmount;
  final double receivedAmount;
  final String status; // 'Paid', 'PartiallyPaid', 'Pending'
  final List<PaymentHistoryEntry> paymentHistory;
  final DateTime createdAt;

  PaymentModel({
    required this.id,
    required this.invoiceNumber,
    required this.invoiceId,
    required this.leadId,
    required this.clientName,
    required this.companyName,
    required this.totalAmount,
    required this.receivedAmount,
    required this.status,
    required this.paymentHistory,
    required this.createdAt,
  });

  double get pendingAmount => totalAmount - receivedAmount;

  factory PaymentModel.fromMap(Map<String, dynamic> data, String docId) {
    final histList = (data['paymentHistory'] as List<dynamic>? ?? [])
        .map((e) => PaymentHistoryEntry.fromMap(e as Map<String, dynamic>))
        .toList();
    return PaymentModel(
      id: docId,
      invoiceNumber: data['invoiceNumber'] ?? '',
      invoiceId: data['invoiceId'] ?? '',
      leadId: data['leadId'] ?? '',
      clientName: data['clientName'] ?? '',
      companyName: data['companyName'] ?? '',
      totalAmount: (data['totalAmount'] ?? 0).toDouble(),
      receivedAmount: (data['receivedAmount'] ?? 0).toDouble(),
      status: data['status'] ?? 'Pending',
      paymentHistory: histList,
      createdAt: data['createdAt'] != null
          ? DateTime.tryParse(data['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'invoiceNumber': invoiceNumber,
      'invoiceId': invoiceId,
      'leadId': leadId,
      'clientName': clientName,
      'companyName': companyName,
      'totalAmount': totalAmount,
      'receivedAmount': receivedAmount,
      'status': status,
      'paymentHistory': paymentHistory.map((e) => e.toMap()).toList(),
      'createdAt': createdAt.toIso8601String(),
    };
  }
}
