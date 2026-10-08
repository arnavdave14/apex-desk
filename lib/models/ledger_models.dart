class Party {
  final int id;
  final String name;
  final String? phone;
  final String? companyName;
  final String? email;
  final String partyType; // 'CUSTOMER' or 'SUPPLIER'
  final int? projectId;
  final String? projectName;
  final double totalBilled;
  final double totalReceived;
  final double balance;
  final DateTime createdAt;
  final DateTime updatedAt;

  Party({
    required this.id,
    required this.name,
    this.phone,
    this.companyName,
    this.email,
    this.partyType = 'CUSTOMER',
    this.projectId,
    this.projectName,
    this.totalBilled = 0.0,
    this.totalReceived = 0.0,
    required this.balance,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Party.fromMap(Map<String, dynamic> map) {
    return Party(
      id: map['id'],
      name: map['name'] ?? '',
      phone: map['phone'],
      companyName: map['company_name'],
      email: map['email'],
      partyType: map['party_type'] ?? 'CUSTOMER',
      projectId: map['project_id'],
      projectName: map['project_name'],
      totalBilled: (map['total_billed'] ?? 0.0).toDouble(),
      totalReceived: (map['total_received'] ?? 0.0).toDouble(),
      balance: (map['balance'] ?? 0.0).toDouble(),
      createdAt: map['created_at'] != null
          ? DateTime.parse(map['created_at'])
          : DateTime.now(),
      updatedAt: map['updated_at'] != null
          ? DateTime.parse(map['updated_at'])
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'phone': phone,
      'company_name': companyName,
      'email': email,
      'party_type': partyType,
      'project_id': projectId,
      'balance': balance,
    };
  }
}

class LedgerTransaction {
  final int id;
  final int partyId;
  final String? partyName;
  final String type; // 'GAVE' or 'GOT'
  final double amount;
  final String? description;
  final String? attachmentUrl;
  final DateTime transactionDate;
  final int? projectId;
  final String? projectName;
  final String? invoiceReference;
  final String? paymentMode; // 'Bank Transfer', 'UPI', 'Cash', 'Cheque', 'Card'
  final String? referenceNo; // UTR or Reference ID
  final int? createdById;
  final String? createdByName;
  final DateTime createdAt;
  final DateTime updatedAt;

  LedgerTransaction({
    required this.id,
    required this.partyId,
    this.partyName,
    required this.type,
    required this.amount,
    this.description,
    this.attachmentUrl,
    required this.transactionDate,
    this.projectId,
    this.projectName,
    this.invoiceReference,
    this.paymentMode,
    this.referenceNo,
    this.createdById,
    this.createdByName,
    required this.createdAt,
    required this.updatedAt,
  });

  factory LedgerTransaction.fromMap(Map<String, dynamic> map) {
    return LedgerTransaction(
      id: map['id'],
      partyId: map['party_id'],
      partyName: map['party_name'],
      type: map['type'],
      amount: (map['amount'] ?? 0.0).toDouble(),
      description: map['description'],
      attachmentUrl: map['attachment_url'],
      transactionDate: map['transaction_date'] != null
          ? DateTime.parse(map['transaction_date'])
          : DateTime.now(),
      projectId: map['project_id'],
      projectName: map['project_name'],
      invoiceReference: map['invoice_reference'],
      paymentMode: map['payment_mode'],
      referenceNo: map['reference_no'],
      createdById: map['created_by_id'],
      createdByName: map['created_by_name'],
      createdAt: map['created_at'] != null
          ? DateTime.parse(map['created_at'])
          : DateTime.now(),
      updatedAt: map['updated_at'] != null
          ? DateTime.parse(map['updated_at'])
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'party_id': partyId,
      'type': type,
      'amount': amount,
      'description': description,
      'attachment_url': attachmentUrl,
      'transaction_date': transactionDate.toIso8601String(),
      'project_id': projectId,
      'invoice_reference': invoiceReference,
      'payment_mode': paymentMode,
      'reference_no': referenceNo,
    };
  }
}

class FinanceSummary {
  final double totalReceivable;
  final double receivedThisMonth;
  final double outstanding;
  final int totalTransactions;

  FinanceSummary({
    required this.totalReceivable,
    required this.receivedThisMonth,
    required this.outstanding,
    required this.totalTransactions,
  });

  factory FinanceSummary.fromMap(Map<String, dynamic> map) {
    return FinanceSummary(
      totalReceivable: (map['total_receivable'] ?? 0.0).toDouble(),
      receivedThisMonth: (map['received_this_month'] ?? 0.0).toDouble(),
      outstanding: (map['outstanding'] ?? 0.0).toDouble(),
      totalTransactions: (map['total_transactions'] ?? 0).toInt(),
    );
  }

  factory FinanceSummary.empty() {
    return FinanceSummary(
      totalReceivable: 0.0,
      receivedThisMonth: 0.0,
      outstanding: 0.0,
      totalTransactions: 0,
    );
  }
}
