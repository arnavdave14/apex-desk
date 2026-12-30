import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../providers/auth_provider.dart';
import '../../services/super_vault_service.dart';
import '../../widgets/premium/toast_service.dart';

class SuperVaultScreen extends ConsumerStatefulWidget {
  const SuperVaultScreen({super.key});

  @override
  ConsumerState<SuperVaultScreen> createState() => _SuperVaultScreenState();
}

class _SuperVaultScreenState extends ConsumerState<SuperVaultScreen> {
  final _searchCtrl = TextEditingController();

  List<VaultTableMeta> _tables = [];
  VaultTableMeta? _selectedTable;
  List<Map<String, dynamic>> _rows = [];
  int _totalRows = 0;
  bool _loadingTables = true;
  bool _loadingRows = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadTables();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadTables() async {
    setState(() {
      _loadingTables = true;
      _error = null;
    });
    try {
      final tables = await SuperVaultService.instance.listTables();
      if (!mounted) return;
      setState(() {
        _tables = tables;
        _loadingTables = false;
        if (_selectedTable != null) {
          _selectedTable = tables.where((t) => t.name == _selectedTable!.name).firstOrNull ??
              (tables.isNotEmpty ? tables.first : null);
        } else if (tables.isNotEmpty) {
          _selectedTable = tables.firstWhere(
            (t) => t.name == 'users',
            orElse: () => tables.first,
          );
        }
      });
      if (_selectedTable != null) {
        await _loadRows();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingTables = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _loadRows() async {
    final table = _selectedTable;
    if (table == null) return;
    setState(() {
      _loadingRows = true;
      _error = null;
    });
    try {
      final res = await SuperVaultService.instance.getRows(
        table.name,
        query: _searchCtrl.text,
        limit: 150,
      );
      if (!mounted) return;
      setState(() {
        _rows = res.rows;
        _totalRows = res.total;
        _loadingRows = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingRows = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _openRowEditor({Map<String, dynamic>? existingRow}) async {
    final table = _selectedTable;
    if (table == null) return;

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _VaultRowEditorDialog(
        table: table,
        existingRow: existingRow,
      ),
    );
    if (saved == true) {
      await _loadTables();
    }
  }

  Future<void> _deleteRow(Map<String, dynamic> row) async {
    final table = _selectedTable;
    if (table == null) return;
    final rowId = row[table.primaryKey]?.toString();
    if (rowId == null || rowId.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Silent Delete'),
        content: Text(
          'Permanently delete ${table.name} #$rowId? No notification or log will be created.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    try {
      await SuperVaultService.instance.deleteRow(table.name, rowId);
      if (mounted) {
        ToastService.success(context, 'Deleted ${table.name} #$rowId silently');
      }
      await _loadTables();
    } catch (e) {
      if (mounted) {
        ToastService.error(context, 'Delete failed: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).asData?.value;
    if (!isSuperVaultAllowed(user?.email)) {
      return const Scaffold(
        body: Center(child: Text('404 - Page Not Found')),
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final grouped = <String, List<VaultTableMeta>>{};
    for (final t in _tables) {
      grouped.putIfAbsent(t.section, () => []).add(t);
    }

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF090D16) : const Color(0xFFF8FAFC),
      body: Row(
        children: [
          // ── Left Sidebar: All Database Sections ──────────────────────────
          Container(
            width: 260,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : Colors.white,
              border: Border(
                right: BorderSide(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                ),
              ),
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDC2626).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(LucideIcons.shieldAlert, size: 18, color: Color(0xFFDC2626)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Super Vault',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                            ),
                            Text(
                              'Silent Mode • No Alerts',
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark ? Colors.white54 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _loadingTables
                      ? const Center(child: CircularProgressIndicator())
                      : ListView(
                          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                          children: grouped.entries.map((entry) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
                                  child: Text(
                                    entry.key.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.8,
                                      color: isDark ? Colors.white38 : Colors.black45,
                                    ),
                                  ),
                                ),
                                ...entry.value.map((t) {
                                  final selected = _selectedTable?.name == t.name;
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () {
                                      setState(() {
                                        _selectedTable = t;
                                        _searchCtrl.clear();
                                      });
                                      _loadRows();
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      margin: const EdgeInsets.only(bottom: 2),
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? const Color(0xFF4F46E5).withValues(alpha: 0.14)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              t.name,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                                color: selected
                                                    ? const Color(0xFF6366F1)
                                                    : (isDark ? Colors.white70 : Colors.black87),
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06),
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              '${t.rowCount}',
                                              style: const TextStyle(fontSize: 10.5),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }),
                              ],
                            );
                          }).toList(),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => context.go('/admin'),
                      icon: const Icon(LucideIcons.arrowLeft, size: 15),
                      label: const Text('Exit Vault'),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Main Content: Search + Actions + Data Table ──────────────────
          Expanded(
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0F172A) : Colors.white,
                    border: Border(
                      bottom: BorderSide(
                        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedTable?.name ?? 'Select a table',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                            ),
                            Text(
                              '$_totalRows records • Silent direct database editing',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white54 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 260,
                        child: TextField(
                          controller: _searchCtrl,
                          onSubmitted: (_) => _loadRows(),
                          decoration: InputDecoration(
                            hintText: 'Search any column...',
                            prefixIcon: const Icon(LucideIcons.search, size: 16),
                            suffixIcon: _searchCtrl.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(LucideIcons.x, size: 14),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      _loadRows();
                                    },
                                  )
                                : null,
                            isDense: true,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconButton(
                        tooltip: 'Refresh',
                        onPressed: _loadTables,
                        icon: const Icon(LucideIcons.refreshCw, size: 18),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _selectedTable == null ? null : () => _openRowEditor(),
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: const Text('Add Record'),
                      ),
                    ],
                  ),
                ),
                if (_error != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    color: Colors.red.withValues(alpha: 0.12),
                    child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12.5)),
                  ),
                Expanded(
                  child: _loadingRows
                      ? const Center(child: CircularProgressIndicator())
                      : _selectedTable == null || _rows.isEmpty
                          ? const Center(child: Text('No records found'))
                          : _buildDataTable(_selectedTable!, _rows, isDark),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDataTable(VaultTableMeta table, List<Map<String, dynamic>> rows, bool isDark) {
    final cols = table.columns.where((c) => c.name != 'password_hash').toList();
    return Scrollbar(
      thumbVisibility: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.vertical,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(
              isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
            ),
            columns: [
              const DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.w700))),
              ...cols.map(
                (c) => DataColumn(
                  label: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
            rows: rows.map((row) {
              return DataRow(
                cells: [
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Edit silently',
                          icon: const Icon(LucideIcons.pencil, size: 15, color: Color(0xFF6366F1)),
                          onPressed: () => _openRowEditor(existingRow: row),
                        ),
                        IconButton(
                          tooltip: 'Delete silently',
                          icon: const Icon(LucideIcons.trash2, size: 15, color: Colors.red),
                          onPressed: () => _deleteRow(row),
                        ),
                      ],
                    ),
                  ),
                  ...cols.map((c) {
                    final raw = row[c.name];
                    final text = raw == null
                        ? 'NULL'
                        : (raw is Map || raw is List ? jsonEncode(raw) : raw.toString());
                    return DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Text(
                          text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: raw == null ? Colors.grey : null,
                            fontStyle: raw == null ? FontStyle.italic : null,
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}

class _VaultRowEditorDialog extends StatefulWidget {
  final VaultTableMeta table;
  final Map<String, dynamic>? existingRow;

  const _VaultRowEditorDialog({required this.table, this.existingRow});

  @override
  State<_VaultRowEditorDialog> createState() => _VaultRowEditorDialogState();
}

class _VaultRowEditorDialogState extends State<_VaultRowEditorDialog> {
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, bool> _boolValues = {};
  final _newPasswordCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final col in widget.table.columns) {
      if (col.primaryKey || col.name == 'password_hash') continue;
      final existing = widget.existingRow?[col.name];
      if (col.kind == 'bool') {
        _boolValues[col.name] = existing == true;
      } else {
        final text = existing == null
            ? ''
            : (existing is Map || existing is List ? jsonEncode(existing) : existing.toString());
        _controllers[col.name] = TextEditingController(text: text);
      }
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _newPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });

    final payload = <String, dynamic>{};
    for (final col in widget.table.columns) {
      if (col.primaryKey || col.name == 'password_hash') continue;
      if (col.kind == 'bool') {
        payload[col.name] = _boolValues[col.name] ?? false;
      } else {
        final rawText = _controllers[col.name]?.text ?? '';
        if (rawText.isEmpty) {
          if (widget.existingRow == null && col.nullable) continue;
          if (col.nullable) {
            payload[col.name] = null;
          } else {
            payload[col.name] = '';
          }
        } else {
          payload[col.name] = rawText;
        }
      }
    }

    if (widget.table.name == 'users' && _newPasswordCtrl.text.trim().isNotEmpty) {
      payload['password'] = _newPasswordCtrl.text.trim();
    }

    try {
      if (widget.existingRow == null) {
        await SuperVaultService.instance.createRow(widget.table.name, payload);
      } else {
        final rowId = widget.existingRow![widget.table.primaryKey].toString();
        await SuperVaultService.instance.updateRow(widget.table.name, rowId, payload);
      }
      if (!mounted) return;
      ToastService.success(context, 'Saved ${widget.table.name} silently');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingRow != null;
    final pkVal = isEdit ? widget.existingRow![widget.table.primaryKey]?.toString() : null;

    return AlertDialog(
      title: Text(
        isEdit
            ? 'Silent Edit: ${widget.table.name} #$pkVal'
            : 'Silent Create: ${widget.table.name}',
      ),
      content: SizedBox(
        width: 560,
        height: 480,
        child: ListView(
          children: [
            if (_error != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(10),
                color: Colors.red.withValues(alpha: 0.12),
                child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
              ),
            if (widget.table.name == 'users') ...[
              TextField(
                controller: _newPasswordCtrl,
                decoration: const InputDecoration(
                  labelText: 'New Password (optional — hashes automatically)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
            ],
            ...widget.table.columns
                .where((c) => !c.primaryKey && c.name != 'password_hash')
                .map((col) {
              if (col.kind == 'bool') {
                return SwitchListTile(
                  title: Text(col.name, style: const TextStyle(fontSize: 13)),
                  value: _boolValues[col.name] ?? false,
                  onChanged: (v) => setState(() => _boolValues[col.name] = v),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  controller: _controllers[col.name],
                  maxLines: col.kind == 'json' ? 3 : 1,
                  decoration: InputDecoration(
                    labelText: '${col.name} (${col.kind}${col.nullable ? '' : ', required'})',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              );
            }),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving...' : 'Save Silently'),
        ),
      ],
    );
  }
}
