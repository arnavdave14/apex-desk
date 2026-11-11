import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/ledger_models.dart';
import '../services/api_client.dart';

// ── Ledger Backend API (PostgreSQL via /api/ledger/*) ─────────────────────────

class LedgerApi {
  /// Fetch all parties and computed balances from PostgreSQL backend.
  static Future<List<Party>> fetchParties() async {
    final resp = await ApiClient.instance.get('/api/ledger/parties');
    if (resp.statusCode != 200) {
      throw Exception(
        ApiClient.extractError(resp, fallback: 'Failed to load parties'),
      );
    }
    final List<dynamic> rows = jsonDecode(resp.body) as List<dynamic>;
    return rows
        .map((r) => Party.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  /// Create a new party in PostgreSQL backend.
  static Future<Party> createParty(String name, String? phone) async {
    final resp = await ApiClient.instance.post(
      '/api/ledger/parties',
      body: {
        'name': name.trim(),
        'phone': (phone != null && phone.trim().isNotEmpty) ? phone.trim() : null,
        'party_type': 'CUSTOMER',
      },
    );
    if (resp.statusCode != 200 && resp.statusCode != 201) {
      throw Exception(
        ApiClient.extractError(resp, fallback: 'Failed to create party'),
      );
    }
    return Party.fromMap(
      Map<String, dynamic>.from(jsonDecode(resp.body) as Map),
    );
  }

  /// Update party name / phone in PostgreSQL backend.
  static Future<void> updateParty(int partyId, String name, String? phone) async {
    final resp = await ApiClient.instance.put(
      '/api/ledger/parties/$partyId',
      body: {
        'name': name.trim(),
        'phone': (phone != null && phone.trim().isNotEmpty) ? phone.trim() : null,
      },
    );
    if (resp.statusCode != 200) {
      throw Exception(
        ApiClient.extractError(resp, fallback: 'Failed to update party'),
      );
    }
  }

  /// Fetch transactions for a party (sorted chronologically oldest-to-newest for timeline).
  static Future<List<LedgerTransaction>> fetchTransactions(int partyId) async {
    final resp = await ApiClient.instance.get(
      '/api/ledger/parties/$partyId/transactions',
    );
    if (resp.statusCode != 200) {
      throw Exception(
        ApiClient.extractError(resp, fallback: 'Failed to load transactions'),
      );
    }
    final List<dynamic> rows = jsonDecode(resp.body) as List<dynamic>;
    final list = rows
        .map((r) => LedgerTransaction.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList();
    list.sort((a, b) {
      final cmp = a.transactionDate.compareTo(b.transactionDate);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });
    return list;
  }

  /// Create a new ledger transaction (GAVE / GOT) in PostgreSQL backend.
  static Future<LedgerTransaction> createTransaction(
    int partyId,
    String type,
    double amount,
    String? description,
    String? attachmentUrl,
    DateTime date,
  ) async {
    final resp = await ApiClient.instance.post(
      '/api/ledger/parties/$partyId/transactions',
      body: {
        'type': type,
        'amount': amount,
        'description': description,
        'attachment_url': attachmentUrl,
        'transaction_date': date.toIso8601String(),
      },
    );
    if (resp.statusCode != 200 && resp.statusCode != 201) {
      throw Exception(
        ApiClient.extractError(resp, fallback: 'Failed to create transaction'),
      );
    }
    return LedgerTransaction.fromMap(
      Map<String, dynamic>.from(jsonDecode(resp.body) as Map),
    );
  }

  /// Update an existing ledger transaction in PostgreSQL backend.
  static Future<void> updateTransaction(
    int transactionId,
    int partyId,
    double amount,
    String? description,
  ) async {
    final resp = await ApiClient.instance.put(
      '/api/ledger/transactions/$transactionId',
      body: {
        'amount': amount,
        'description': description,
      },
    );
    if (resp.statusCode != 200) {
      throw Exception(
        ApiClient.extractError(resp, fallback: 'Failed to update transaction'),
      );
    }
  }

  /// Delete a ledger transaction in PostgreSQL backend.
  static Future<void> deleteTransaction(int transactionId, int partyId) async {
    final resp = await ApiClient.instance.delete(
      '/api/ledger/transactions/$transactionId',
    );
    if (resp.statusCode != 200) {
      throw Exception(
        ApiClient.extractError(resp, fallback: 'Failed to delete transaction'),
      );
    }
  }

  /// Delete a party and cascade-delete its transactions in PostgreSQL backend.
  static Future<void> deleteParty(int partyId) async {
    final resp = await ApiClient.instance.delete(
      '/api/ledger/parties/$partyId',
    );
    if (resp.statusCode != 200) {
      throw Exception(
        ApiClient.extractError(resp, fallback: 'Failed to delete party'),
      );
    }
  }
}

// ── Riverpod Providers ────────────────────────────────────────────────────────

final partiesProvider = FutureProvider.autoDispose<List<Party>>((ref) async {
  return await LedgerApi.fetchParties();
});

final partyTransactionsProvider =
    FutureProvider.family.autoDispose<List<LedgerTransaction>, int>((ref, partyId) async {
  return await LedgerApi.fetchTransactions(partyId);
});
