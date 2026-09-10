import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class LedgerDatabase {
  LedgerDatabase._();
  static final LedgerDatabase instance = LedgerDatabase._();

  Database? _db;

  Future<Database> get database async {
    _db ??= await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    // Desktop ke liye FFI initialize karo
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'ledger.db');

    debugPrint('[LedgerDB] Opening database at: $path');

    return await openDatabase(
      path,
      version: 1,
      onCreate: _onCreate,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE parties (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT,
        balance REAL NOT NULL DEFAULT 0.0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE ledger_transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        party_id INTEGER NOT NULL,
        type TEXT NOT NULL,
        amount REAL NOT NULL,
        description TEXT,
        attachment_url TEXT,
        transaction_date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (party_id) REFERENCES parties (id) ON DELETE CASCADE
      )
    ''');

    debugPrint('[LedgerDB] Tables created successfully.');
  }

  // ── PARTIES ──────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getAllParties() async {
    final db = await database;
    return db.query('parties', orderBy: 'name ASC');
  }

  Future<int> insertParty(Map<String, dynamic> party) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    party['created_at'] = now;
    party['updated_at'] = now;
    party['balance'] = party['balance'] ?? 0.0;
    return db.insert('parties', party);
  }

  Future<void> updatePartyBalance(int partyId, double newBalance) async {
    final db = await database;
    await db.update(
      'parties',
      {'balance': newBalance, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [partyId],
    );
  }

  Future<void> updatePartyPhone(int partyId, String phone) async {
    final db = await database;
    await db.update(
      'parties',
      {'phone': phone, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [partyId],
    );
  }

  Future<void> updateParty(int partyId, String name, String? phone) async {
    final db = await database;
    await db.update(
      'parties',
      {
        'name': name,
        'phone': phone,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [partyId],
    );
  }

  Future<void> deleteParty(int partyId) async {
    final db = await database;
    await db.delete('parties', where: 'id = ?', whereArgs: [partyId]);
  }

  // ── TRANSACTIONS ─────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getTransactionsForParty(int partyId) async {
    final db = await database;
    return db.query(
      'ledger_transactions',
      where: 'party_id = ?',
      whereArgs: [partyId],
      orderBy: 'transaction_date ASC, id ASC',
    );
  }

  Future<int> insertTransaction(Map<String, dynamic> txn) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    txn['created_at'] = now;
    txn['updated_at'] = now;
    return db.insert('ledger_transactions', txn);
  }

  Future<void> deleteTransaction(int txnId) async {
    final db = await database;
    await db.delete('ledger_transactions', where: 'id = ?', whereArgs: [txnId]);
  }

  Future<void> updateTransaction(int txnId, Map<String, dynamic> data) async {
    final db = await database;
    data['updated_at'] = DateTime.now().toIso8601String();
    await db.update('ledger_transactions', data, where: 'id = ?', whereArgs: [txnId]);
  }

  /// Party ki balance recalculate karke update karo
  Future<double> recalculateAndUpdateBalance(int partyId) async {
    final db = await database;
    final txns = await db.query(
      'ledger_transactions',
      where: 'party_id = ?',
      whereArgs: [partyId],
    );

    double balance = 0.0;
    for (final t in txns) {
      final amount = (t['amount'] as num).toDouble();
      if (t['type'] == 'GAVE') {
        balance += amount; // Kanta / Maal Diya -> Lene hain (Receivable)
      } else {
        balance -= amount; // Payment Aaya -> Hisab kam hua
      }
    }

    await updatePartyBalance(partyId, balance);
    return balance;
  }
}
