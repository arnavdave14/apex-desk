import 'dart:convert';
import 'api_client.dart';

const Set<String> kSuperVaultAllowedEmails = {
  'hatimpress786@gmail.com',
  'davearnav4@gmail.com',
};

bool isSuperVaultAllowed(String? email) {
  if (email == null) return false;
  return kSuperVaultAllowedEmails.contains(email.trim().toLowerCase());
}

class VaultColumnMeta {
  final String name;
  final String kind;
  final bool nullable;
  final bool primaryKey;

  const VaultColumnMeta({
    required this.name,
    required this.kind,
    required this.nullable,
    required this.primaryKey,
  });

  factory VaultColumnMeta.fromJson(Map<String, dynamic> json) {
    return VaultColumnMeta(
      name: (json['name'] ?? '').toString(),
      kind: (json['kind'] ?? 'string').toString(),
      nullable: json['nullable'] != false,
      primaryKey: json['primary_key'] == true,
    );
  }
}

class VaultTableMeta {
  final String name;
  final String section;
  final int rowCount;
  final String primaryKey;
  final List<VaultColumnMeta> columns;

  const VaultTableMeta({
    required this.name,
    required this.section,
    required this.rowCount,
    required this.primaryKey,
    required this.columns,
  });

  factory VaultTableMeta.fromJson(Map<String, dynamic> json) {
    final cols = (json['columns'] as List<dynamic>? ?? const [])
        .map((c) => VaultColumnMeta.fromJson(Map<String, dynamic>.from(c as Map)))
        .toList();
    return VaultTableMeta(
      name: (json['name'] ?? '').toString(),
      section: (json['section'] ?? 'System & Settings').toString(),
      rowCount: (json['row_count'] as num?)?.toInt() ?? 0,
      primaryKey: (json['primary_key'] ?? 'id').toString(),
      columns: cols,
    );
  }
}

class SuperVaultService {
  SuperVaultService._();
  static final SuperVaultService instance = SuperVaultService._();

  Future<List<VaultTableMeta>> listTables() async {
    final resp = await ApiClient.instance.get('/api/super-vault/tables');
    if (resp.statusCode != 200) {
      throw Exception('Failed to load tables (${resp.statusCode})');
    }
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final list = decoded['tables'] as List<dynamic>? ?? const [];
    return list
        .map((t) => VaultTableMeta.fromJson(Map<String, dynamic>.from(t as Map)))
        .toList();
  }

  Future<({int total, List<Map<String, dynamic>> rows})> getRows(
    String tableName, {
    String? query,
    int limit = 100,
    int offset = 0,
  }) async {
    final qp = <String, String>{
      'limit': '$limit',
      'offset': '$offset',
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
    };
    final qs = Uri(queryParameters: qp).query;
    final resp = await ApiClient.instance.get('/api/super-vault/tables/$tableName?$qs');
    if (resp.statusCode != 200) {
      throw Exception('Failed to load rows (${resp.statusCode})');
    }
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final rawRows = decoded['rows'] as List<dynamic>? ?? const [];
    return (
      total: (decoded['total'] as num?)?.toInt() ?? rawRows.length,
      rows: rawRows.map((r) => Map<String, dynamic>.from(r as Map)).toList(),
    );
  }

  Future<Map<String, dynamic>> createRow(String tableName, Map<String, dynamic> data) async {
    final resp = await ApiClient.instance.post(
      '/api/super-vault/tables/$tableName',
      body: {'data': data},
    );
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode != 200 && resp.statusCode != 201) {
      throw Exception(decoded['detail'] ?? 'Create failed');
    }
    return Map<String, dynamic>.from(decoded['row'] as Map);
  }

  Future<Map<String, dynamic>> updateRow(
    String tableName,
    String rowId,
    Map<String, dynamic> data,
  ) async {
    final resp = await ApiClient.instance.patch(
      '/api/super-vault/tables/$tableName/$rowId',
      body: {'data': data},
    );
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode != 200) {
      throw Exception(decoded['detail'] ?? 'Update failed');
    }
    return Map<String, dynamic>.from(decoded['row'] as Map);
  }

  Future<void> deleteRow(String tableName, String rowId) async {
    final resp = await ApiClient.instance.delete('/api/super-vault/tables/$tableName/$rowId');
    if (resp.statusCode != 200) {
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      throw Exception(decoded['detail'] ?? 'Delete failed');
    }
  }
}
