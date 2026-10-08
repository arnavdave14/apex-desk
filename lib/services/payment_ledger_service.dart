import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ledger_models.dart';
import 'api_config.dart';
import 'auth_service.dart';

class PaymentLedgerService {
  static final PaymentLedgerService instance = PaymentLedgerService._internal();
  PaymentLedgerService._internal();
  factory PaymentLedgerService() => instance;

  Future<String?> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('jwt_token');
    if (token == null || token.isEmpty) {
      final authService = AuthService();
      await authService.autoAuthenticateDevSession();
      token = prefs.getString('jwt_token');
    }
    return token;
  }

  Map<String, String> _headers(String token) => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      };

  /// Fetch overall financial metrics for the business khata
  Future<FinanceSummary> fetchFinanceSummary() async {
    try {
      final token = await _getToken();
      if (token == null) return FinanceSummary.empty();

      final uri = Uri.parse('${ApiConfig.baseUrl}/api/ledger/summary');
      final response = await http.get(uri, headers: _headers(token));
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        return FinanceSummary.fromMap(data);
      } else {
        debugPrint(
            'fetchFinanceSummary error: ${response.statusCode} -> ${response.body}');
      }
    } catch (e) {
      debugPrint('fetchFinanceSummary exception: $e');
    }
    return FinanceSummary.empty();
  }

  /// Fetch parties (filtered by customer/supplier or search)
  Future<List<Party>> fetchParties({String? partyType, String? search}) async {
    try {
      final token = await _getToken();
      if (token == null) return [];

      final queryParams = <String, String>{};
      if (partyType != null && partyType.isNotEmpty) {
        queryParams['party_type'] = partyType;
      }
      if (search != null && search.isNotEmpty) {
        queryParams['search'] = search;
      }

      final uri = Uri.parse('${ApiConfig.baseUrl}/api/ledger/parties').replace(
          queryParameters: queryParams.isNotEmpty ? queryParams : null);

      final response = await http.get(uri, headers: _headers(token));
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => Party.fromMap(json)).toList();
      } else {
        debugPrint(
            'fetchParties error: ${response.statusCode} -> ${response.body}');
      }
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
      final token = await _getToken();
      if (token == null) return null;

      final uri = Uri.parse('${ApiConfig.baseUrl}/api/ledger/parties');
      final body = jsonEncode({
        'name': name,
        'phone': phone,
        'company_name': companyName,
        'email': email,
        'party_type': partyType,
        'project_id': projectId,
      });

      final response =
          await http.post(uri, headers: _headers(token), body: body);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200 || response.statusCode == 201) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        return Party.fromMap(data);
      } else {
        final err = jsonDecode(response.body);
        throw Exception(err['detail'] ?? 'Failed to create party');
      }
    } catch (e) {
      debugPrint('createParty exception: $e');
      rethrow;
    }
  }

  /// Auto-sync parties from existing projects
  Future<Map<String, dynamic>> syncPartiesFromProjects() async {
    try {
      final token = await _getToken();
      if (token == null) {
        return {'status': 'error', 'message': 'Not authenticated'};
      }

      final uri = Uri.parse(
          '${ApiConfig.baseUrl}/api/ledger/parties/sync-from-projects');
      final response = await http.post(uri, headers: _headers(token));
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        return {'status': 'error', 'message': response.body};
      }
    } catch (e) {
      return {'status': 'error', 'message': e.toString()};
    }
  }

  /// Fetch transactions for a specific party
  Future<List<LedgerTransaction>> fetchTransactions(int partyId) async {
    try {
      final token = await _getToken();
      if (token == null) return [];

      final uri = Uri.parse(
          '${ApiConfig.baseUrl}/api/ledger/parties/$partyId/transactions');
      final response = await http.get(uri, headers: _headers(token));
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => LedgerTransaction.fromMap(json)).toList();
      } else {
        debugPrint(
            'fetchTransactions error: ${response.statusCode} -> ${response.body}');
      }
    } catch (e) {
      debugPrint('fetchTransactions exception: $e');
    }
    return [];
  }

  /// Record a payment (GOT) or an invoice (GAVE)
  Future<LedgerTransaction> createTransaction({
    required int partyId,
    required String type, // 'GAVE' or 'GOT'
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
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated. Please log in.');

      final uri = Uri.parse(
          '${ApiConfig.baseUrl}/api/ledger/parties/$partyId/transactions');
      final body = jsonEncode({
        'type': type,
        'amount': amount,
        'description': description,
        'attachment_url': attachmentUrl,
        'transaction_date': transactionDate.toIso8601String(),
        'project_id': projectId,
        'invoice_reference': invoiceReference,
        'payment_mode': paymentMode,
        'reference_no': referenceNo,
      });

      final response =
          await http.post(uri, headers: _headers(token), body: body);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200 || response.statusCode == 201) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        return LedgerTransaction.fromMap(data);
      } else {
        String msg = 'Failed to record transaction';
        try {
          final err = jsonDecode(response.body);
          if (err is Map && err.containsKey('detail')) {
            msg = err['detail'].toString();
          }
        } catch (_) {}
        throw Exception(msg);
      }
    } catch (e) {
      debugPrint('createTransaction exception: $e');
      rethrow;
    }
  }

  /// Delete a transaction
  Future<bool> deleteTransaction(int transactionId) async {
    try {
      final token = await _getToken();
      if (token == null) return false;

      final uri = Uri.parse(
          '${ApiConfig.baseUrl}/api/ledger/transactions/$transactionId');
      final response = await http.delete(uri, headers: _headers(token));
      ApiConfig.checkRevokedSession(response);

      return response.statusCode == 200;
    } catch (e) {
      debugPrint('deleteTransaction error: $e');
      return false;
    }
  }

  /// Upload receipt / proof attachment
  Future<String?> uploadReceipt(Uint8List fileBytes, String filename) async {
    try {
      final token = await _getToken();
      if (token == null) return null;

      final uri = Uri.parse('${ApiConfig.baseUrl}/api/ledger/upload');
      final request = http.MultipartRequest('POST', uri);
      request.headers['Authorization'] = 'Bearer $token';

      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          fileBytes,
          filename: filename,
        ),
      );

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return data['url'] as String?;
      } else {
        debugPrint(
            'uploadReceipt failed: ${response.statusCode} -> ${response.body}');
      }
    } catch (e) {
      debugPrint('uploadReceipt error: $e');
    }
    return null;
  }
}
