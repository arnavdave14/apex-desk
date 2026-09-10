class Party {
  final int id;
  final String name;
  final String? phone;
  final double balance;
  final DateTime createdAt;
  final DateTime updatedAt;

  Party({
    required this.id,
    required this.name,
    this.phone,
    required this.balance,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Party.fromMap(Map<String, dynamic> map) {
    return Party(
      id: map['id'],
      name: map['name'],
      phone: map['phone'],
      balance: (map['balance'] ?? 0.0).toDouble(),
      createdAt: DateTime.parse(map['created_at']),
      updatedAt: DateTime.parse(map['updated_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'phone': phone,
      'balance': balance,
    };
  }
}

class LedgerTransaction {
  final int id;
  final int partyId;
  final String type; // 'GAVE' or 'GOT'
  final double amount;
  final String? description;
  final String? attachmentUrl;
  final DateTime transactionDate;
  final DateTime createdAt;
  final DateTime updatedAt;

  LedgerTransaction({
    required this.id,
    required this.partyId,
    required this.type,
    required this.amount,
    this.description,
    this.attachmentUrl,
    required this.transactionDate,
    required this.createdAt,
    required this.updatedAt,
  });

  factory LedgerTransaction.fromMap(Map<String, dynamic> map) {
    return LedgerTransaction(
      id: map['id'],
      partyId: map['party_id'],
      type: map['type'],
      amount: (map['amount'] ?? 0.0).toDouble(),
      description: map['description'],
      attachmentUrl: map['attachment_url'],
      transactionDate: DateTime.parse(map['transaction_date']),
      createdAt: DateTime.parse(map['created_at']),
      updatedAt: DateTime.parse(map['updated_at']),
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
    };
  }
}
