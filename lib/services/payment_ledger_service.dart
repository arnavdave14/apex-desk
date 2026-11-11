import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/ledger_models.dart';
import 'api_client.dart';

class PaymentLedgerService {
  static final PaymentLedgerService instance = PaymentLedgerService._internal();
  PaymentLedgerService._internal();
  factory PaymentLedgerService() => instance;

  final ApiClient _api = ApiClient.instance;

  /// Fetch overall financial metrics for the business khata
  Future<FinanceSummary> fetchFinanceSummary() async {
    try {
      if (await _api.getToken() == null) return FinanceSummary.empty();
      final response = await _api.get('/api/ledger/summary');
      if (response.statusCode == 200) {
        return FinanceSummary.fromMap(
          jsonDecode(response.body) as Map<String, dynamic>,
        );
      }
      debugPrint(
        'fetchFinanceSummary error: ${response.statusCode} -> ${response.body}',
      );
    } catch (e) {
      debugPrint('fetchFinanceSummary exception: $e');
    }
    return FinanceSummary.empty();
  }

  /// Fetch parties (filtered by customer/supplier or search)
  Future<List<Party>> fetchParties({String? partyType, String? search}) async {
    try {
      if (await _api.getToken() == null) return [];
      final response = await _api.get(
        '/api/ledger/parties',
        queryParams: {
          if (partyType != null && partyType.isNotEmpty) 'party_type': partyType,
          if (search != null && search.isNotEmpty) 'search': search,
        },
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => Party.fromMap(json)).toList();
      }
      debugPrint(
        'fetchParties error: ${response.statusCode} -> ${response.body}',
      );
    } catch (e) {
      debugPrint('fetchParties exception: $e');
    }
    return [];
  }

  /// Create a new party
  Future<Party?> createParty({
    required String name,
    String? phone,
    String? companyName,
    String? email,
    String partyType = 'CUSTOMER',
    int? projectId,
  }) async {
    try {
      if (await _api.getToken() == null) return null;
      final response = await _api.post(
        '/api/ledger/parties',
        body: {
          'name': name,
          'phone': phone,
          'company_name': companyName,
          'email': email,
          'party_type': partyType,
          'project_id': projectId,
        },
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return Party.fromMap(jsonDecode(response.body) as Map<String, dynamic>);
      }
      throw Exception(
        ApiClient.extractError(response, fallback: 'Failed to create party'),
      );
    } catch (e) {
      debugPrint('createParty exception: $e');
      rethrow;
    }
  }

  /// Auto-sync parties from existing projects
  Future<Map<String, dynamic>> syncPartiesFromProjects() async {
    try {
      if (await _api.getToken() == null) {
        return {'status': 'error', 'message': 'Not authenticated'};
      }
      final response = await _api.post('/api/ledger/parties/sync-from-projects');
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {'status': 'error', 'message': response.body};
    } catch (e) {
      return {'status': 'error', 'message': e.toString()};
    }
  }

  /// Fetch transactions for a specific party
  Future<List<LedgerTransaction>> fetchTransactions(int partyId) async {
    try {
      if (await _api.getToken() == null) return [];
      final response = await _api.get('/api/ledger/parties/$partyId/transactions');
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => LedgerTransaction.fromMap(json)).toList();
      }
      debugPrint(
        'fetchTransactions error: ${response.statusCode} -> ${response.body}',
      );
    } catch (e) {
      debugPrint('fetchTransactions exception: $e');
    }
    return [];
  }

  /// Record a payment (GOT) or an invoice (GAVE)
  Future<LedgerTransaction> createTransaction({
    required int partyId,
    required String type,
    required double amount,
    String? description,
    String? attachmentUrl,
    required DateTime transactionDate,
    int? projectId,
    String? invoiceReference,
    String? paymentMode,
    String? referenceNo,
  }) async {
    try {
      if (await _api.getToken() == null) {
        throw Exception('Not authenticated. Please log in.');
      }
      final response = await _api.post(
        '/api/ledger/parties/$partyId/transactions',
        body: {
          'type': type,
          'amount': amount,
          'description': description,
          'attachment_url': attachmentUrl,
          'transaction_date': transactionDate.toIso8601String(),
          'project_id': projectId,
          'invoice_reference': invoiceReference,
          'payment_mode': paymentMode,
          'reference_no': referenceNo,
        },
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return LedgerTransaction.fromMap(
          jsonDecode(response.body) as Map<String, dynamic>,
        );
      }
      throw Exception(
        ApiClient.extractError(response, fallback: 'Failed to record transaction'),
      );
    } catch (e) {
      debugPrint('createTransaction exception: $e');
      rethrow;
    }
  }

  /// Delete a transaction
  Future<bool> deleteTransaction(int transactionId) async {
    try {
      if (await _api.getToken() == null) return false;
      final response = await _api.delete('/api/ledger/transactions/$transactionId');
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('deleteTransaction error: $e');
      return false;
    }
  }

  /// Upload receipt / proof attachment
  Future<String?> uploadReceipt(Uint8List fileBytes, String filename) async {
    try {
      if (await _api.getToken() == null) return null;
      final response = await _api.uploadBytes(
        '/api/ledger/upload',
        fileBytes,
        filename,
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return data['url'] as String?;
      }
      debugPrint('uploadReceipt failed: ${response.statusCode} -> ${response.body}');
    } catch (e) {
      debugPrint('uploadReceipt error: $e');
    }
    return null;
  }
}
