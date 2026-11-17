import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../models/ledger_models.dart';
import '../services/payment_ledger_service.dart';

// State classes for Payment Screen
class PaymentKhataState {
  final bool isLoading;
  final String? errorMessage;
  final FinanceSummary summary;
  final List<Party> parties;
  final int? selectedPartyId;
  final List<LedgerTransaction> transactions;
  final bool isLoadingTransactions;

  PaymentKhataState({
    this.isLoading = false,
    this.errorMessage,
    required this.summary,
    this.parties = const [],
    this.selectedPartyId,
    this.transactions = const [],
    this.isLoadingTransactions = false,
  });

  PaymentKhataState copyWith({
    bool? isLoading,
    String? errorMessage,
    FinanceSummary? summary,
    List<Party>? parties,
    int? selectedPartyId,
    bool clearSelected = false,
    List<LedgerTransaction>? transactions,
    bool? isLoadingTransactions,
  }) {
    return PaymentKhataState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      summary: summary ?? this.summary,
      parties: parties ?? this.parties,
      selectedPartyId:
          clearSelected ? null : (selectedPartyId ?? this.selectedPartyId),
      transactions: transactions ?? this.transactions,
      isLoadingTransactions:
          isLoadingTransactions ?? this.isLoadingTransactions,
    );
  }
}

class PaymentKhataNotifier extends StateNotifier<PaymentKhataState> {
  final PaymentLedgerService _service = PaymentLedgerService.instance;

  PaymentKhataNotifier()
      : super(PaymentKhataState(
            summary: FinanceSummary.empty(), isLoading: true)) {
    loadInitialData();
  }

  Future<void> loadInitialData({bool forceSync = false}) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      // 1. Fetch parties & summary in parallel with strict timeouts to prevent infinite loading
      final partiesFuture = _service
          .fetchParties(partyType: 'CUSTOMER')
          .timeout(const Duration(seconds: 8), onTimeout: () => []);
      final summaryFuture = _service
          .fetchFinanceSummary()
          .timeout(const Duration(seconds: 8),
              onTimeout: () => FinanceSummary.empty());

      final results = await Future.wait([partiesFuture, summaryFuture]);
      var parties = results[0] as List<Party>;
      final summary = results[1] as FinanceSummary;

      // Only attempt sync from projects if explicitly requested
      if (forceSync && parties.isEmpty) {
        try {
          await _service
              .syncPartiesFromProjects()
              .timeout(const Duration(seconds: 6));
          parties = await _service
              .fetchParties(partyType: 'CUSTOMER')
              .timeout(const Duration(seconds: 6), onTimeout: () => []);
        } catch (e) {
          debugPrint('Silent auto-sync from projects skipped: $e');
        }
      }

      int? selectedId = state.selectedPartyId;
      if (selectedId == null && parties.isNotEmpty) {
        selectedId = parties.first.id;
      } else if (selectedId != null &&
          !parties.any((p) => p.id == selectedId)) {
        selectedId = parties.isNotEmpty ? parties.first.id : null;
      }

      state = state.copyWith(
        isLoading: false,
        summary: summary,
        parties: parties,
        selectedPartyId: selectedId,
      );

      if (selectedId != null) {
        await loadTransactionsForParty(selectedId);
      }
    } catch (e) {
      debugPrint('PaymentKhataNotifier.loadInitialData error: $e');
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Failed to load financial records: $e',
      );
    } finally {
      // Ensure isLoading can NEVER remain stuck as true
      if (state.isLoading) {
        state = state.copyWith(isLoading: false);
      }
    }
  }

  Future<void> refresh() => loadInitialData();

  Future<void> selectParty(int partyId) async {
    if (state.selectedPartyId == partyId && state.transactions.isNotEmpty) {
      return;
    }
    state = state.copyWith(selectedPartyId: partyId);
    await loadTransactionsForParty(partyId);
  }

  Future<void> loadTransactionsForParty(int partyId) async {
    state = state.copyWith(isLoadingTransactions: true);
    try {
      final txs = await _service
          .fetchTransactions(partyId)
          .timeout(const Duration(seconds: 8), onTimeout: () => []);
      state = state.copyWith(
        transactions: txs,
        isLoadingTransactions: false,
      );
    } catch (e) {
      debugPrint('loadTransactionsForParty error: $e');
      state = state.copyWith(
        isLoadingTransactions: false,
        errorMessage: 'Failed to load transactions: $e',
      );
    } finally {
      if (state.isLoadingTransactions) {
        state = state.copyWith(isLoadingTransactions: false);
      }
    }
  }

  Future<void> recordPayment({
    required int partyId,
    required double amount,
    required String paymentMode,
    String? referenceNo,
    required DateTime date,
    String? notes,
    int? projectId,
    String? invoiceReference,
    String? attachmentUrl,
  }) async {
    try {
      // 1. Persist transaction (GOT) to backend
      await _service.createTransaction(
        partyId: partyId,
        type: 'GOT', // Got payment from customer
        amount: amount,
        description: notes,
        attachmentUrl: attachmentUrl,
        transactionDate: date,
        projectId: projectId,
        invoiceReference: invoiceReference,
        paymentMode: paymentMode,
        referenceNo: referenceNo,
      );

      // 2. Refresh parties, summary, and current party transactions
      final updatedParties = await _service.fetchParties(partyType: 'CUSTOMER');
      final updatedSummary = await _service.fetchFinanceSummary();
      final updatedTxs = await _service.fetchTransactions(partyId);

      state = state.copyWith(
        parties: updatedParties,
        summary: updatedSummary,
        transactions: updatedTxs,
      );
    } catch (e) {
      rethrow;
    }
  }

  Future<void> recordInvoice({
    required int partyId,
    required double amount,
    required DateTime date,
    String? description,
    int? projectId,
    String? invoiceReference,
  }) async {
    try {
      // 1. Persist bill/invoice (GAVE) to backend
      await _service.createTransaction(
        partyId: partyId,
        type: 'GAVE', // Gave goods/services (Invoiced)
        amount: amount,
        description: description,
        transactionDate: date,
        projectId: projectId,
        invoiceReference: invoiceReference,
      );

      // 2. Refresh
      final updatedParties = await _service.fetchParties(partyType: 'CUSTOMER');
      final updatedSummary = await _service.fetchFinanceSummary();
      final updatedTxs = await _service.fetchTransactions(partyId);

      state = state.copyWith(
        parties: updatedParties,
        summary: updatedSummary,
        transactions: updatedTxs,
      );
    } catch (e) {
      rethrow;
    }
  }

  Future<Party?> createClientParty({
    required String name,
    String? phone,
    String? companyName,
    String? email,
    int? projectId,
  }) async {
    try {
      final newParty = await _service.createParty(
        name: name,
        phone: phone,
        companyName: companyName,
        email: email,
        partyType: 'CUSTOMER',
        projectId: projectId,
      );

      if (newParty != null) {
        final updatedParties =
            await _service.fetchParties(partyType: 'CUSTOMER');
        state = state.copyWith(
          parties: updatedParties,
          selectedPartyId: newParty.id,
        );
        await loadTransactionsForParty(newParty.id);
      }
      return newParty;
    } catch (e) {
      rethrow;
    }
  }

  Future<void> syncFromProjects() async {
    state = state.copyWith(isLoading: true);
    try {
      await _service
          .syncPartiesFromProjects()
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('syncFromProjects exception: $e');
    } finally {
      await loadInitialData(forceSync: false);
    }
  }

  Future<String?> uploadProof(Uint8List bytes, String filename) async {
    return await _service.uploadReceipt(bytes, filename);
  }
}

final paymentKhataProvider =
    StateNotifierProvider<PaymentKhataNotifier, PaymentKhataState>((ref) {
  return PaymentKhataNotifier();
});
