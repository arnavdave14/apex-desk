import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/ledger_models.dart';
import '../database/ledger_database.dart';

// ── Ledger Local DB API (replaces old http API) ──────────────────────────────

class LedgerApi {
  /// Sabhi parties local database se fetch karo
  static Future<List<Party>> fetchParties() async {
    final raw = await LedgerDatabase.instance.getAllParties();
    for (final r in raw) {
      await LedgerDatabase.instance.recalculateAndUpdateBalance(r['id'] as int);
    }
    final rows = await LedgerDatabase.instance.getAllParties();
    return rows.map((r) => Party.fromMap(r)).toList();
  }

  /// Nayi party create karo aur local database me save karo
  static Future<Party> createParty(String name, String? phone) async {
    final now = DateTime.now();
    final id = await LedgerDatabase.instance.insertParty({
      'name': name,
      'phone': phone,
    });
    return Party(
      id: id,
      name: name,
      phone: phone,
      balance: 0.0,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Party ka name aur phone update karo
  static Future<void> updateParty(int partyId, String name, String? phone) async {
    await LedgerDatabase.instance.updateParty(partyId, name, phone);
  }

  /// Kisi party ki transactions local database se fetch karo
  static Future<List<LedgerTransaction>> fetchTransactions(int partyId) async {
    final rows = await LedgerDatabase.instance.getTransactionsForParty(partyId);
    return rows.map((r) => LedgerTransaction.fromMap(r)).toList();
  }

  /// Nayi transaction create karo (GAVE ya GOT) aur party balance update karo
  static Future<LedgerTransaction> createTransaction(
    int partyId,
    String type,
    double amount,
    String? description,
    String? attachmentUrl,
    DateTime date,
  ) async {
    final now = DateTime.now();
    final id = await LedgerDatabase.instance.insertTransaction({
      'party_id': partyId,
      'type': type,
      'amount': amount,
      'description': description,
      'attachment_url': attachmentUrl,
      'transaction_date': date.toIso8601String(),
    });

    // Party ki balance automatically recalculate karo
    await LedgerDatabase.instance.recalculateAndUpdateBalance(partyId);

    return LedgerTransaction(
      id: id,
      partyId: partyId,
      type: type,
      amount: amount,
      description: description,
      attachmentUrl: attachmentUrl,
      transactionDate: date,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Transaction update karo aur party balance recalculate karo
  static Future<void> updateTransaction(int transactionId, int partyId, double amount, String? description) async {
    await LedgerDatabase.instance.updateTransaction(transactionId, {
      'amount': amount,
      'description': description,
    });
    await LedgerDatabase.instance.recalculateAndUpdateBalance(partyId);
  }

  /// Transaction delete karo aur party balance recalculate karo
  static Future<void> deleteTransaction(int transactionId, int partyId) async {
    await LedgerDatabase.instance.deleteTransaction(transactionId);
    await LedgerDatabase.instance.recalculateAndUpdateBalance(partyId);
  }

  /// Party delete karo (uski sab transactions bhi cascade se delete ho jaengi)
  static Future<void> deleteParty(int partyId) async {
    await LedgerDatabase.instance.deleteParty(partyId);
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

