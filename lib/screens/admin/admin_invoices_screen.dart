import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../models/invoice_model.dart';
import '../../theme/app_colors.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';
import 'package:project_office/utils/workspace_utils.dart';

import '../../mock/demo_finance.dart';

// ---- Provider ----
final invoicesProvider =
    StateNotifierProvider<InvoicesNotifier, List<InvoiceModel>>((ref) {
      return InvoicesNotifier();
    });

class InvoicesNotifier extends StateNotifier<List<InvoiceModel>> {
  InvoicesNotifier() : super(_dummyInvoices);

  void add(InvoiceModel inv) => state = [inv, ...state];
  void updateStatus(String id, String status) {
    state = state.map((inv) {
      if (inv.id == id) {
        return InvoiceModel(
          id: inv.id,
          invoiceNumber: inv.invoiceNumber,
          leadId: inv.leadId,
          leadName: inv.leadName,
          clientName: inv.clientName,
          companyName: inv.companyName,
          amount: inv.amount,
          status: status,
          invoiceDate: inv.invoiceDate,
          dueDate: inv.dueDate,
          projectId: inv.projectId,
          createdAt: inv.createdAt,
        );
      }
      return inv;
    }).toList();
  }

  void delete(String id) => state = state.where((inv) => inv.id != id).toList();
}

final _dummyInvoices = DemoFinanceData.invoices;

class AdminInvoicesScreen extends ConsumerStatefulWidget {
  const AdminInvoicesScreen({super.key});

  @override
  ConsumerState<AdminInvoicesScreen> createState() =>
      _AdminInvoicesScreenState();
}

class _AdminInvoicesScreenState extends ConsumerState<AdminInvoicesScreen> {
  String _filterStatus = 'All';
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final invoices = ref.watch(invoicesProvider);
    final fmt = NumberFormat('#,##,###', 'en_IN');

    final filtered = invoices.where((inv) {
      final matchStatus = _filterStatus == 'All' || inv.status == _filterStatus;
      final matchSearch =
          inv.invoiceNumber.toLowerCase().contains(_search.toLowerCase()) ||
          inv.clientName.toLowerCase().contains(_search.toLowerCase());
      return matchStatus && matchSearch;
    }).toList();

    // Summary
    final totalAmount = invoices.fold<double>(0, (s, inv) => s + inv.amount);
    final paid = invoices
        .where((inv) => inv.status == 'Paid')
        .fold<double>(0, (s, inv) => s + inv.amount);
    final pending = invoices
        .where((inv) => inv.status == 'Pending' || inv.status == 'Sent')
        .fold<double>(0, (s, inv) => s + inv.amount);
    final overdue = invoices.where((inv) => inv.status == 'Overdue').length;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Invoices',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Manage client invoices and payment tracking.',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: () => _showAddDialog(context),
                icon: Icon(LucideIcons.fileText, size: 18, color: isDark ? Colors.white : const Color(0xFF0F172A)),
                label: Text('New Invoice', style: TextStyle(color: isDark ? Colors.white : const Color(0xFF0F172A), fontWeight: FontWeight.w600)),
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                  side: BorderSide(
                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                    width: 1.0,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Summary cards
          Row(
            children: [
              _amountCard(
                'Total Invoiced',
                '₹${fmt.format(totalAmount.toInt())}',
                AppColors.primary,
                LucideIcons.fileText,
                isDark,
              ),
              const SizedBox(width: 14),
              _amountCard(
                'Paid',
                '₹${fmt.format(paid.toInt())}',
                AppColors.success,
                LucideIcons.checkCircle,
                isDark,
              ),
              const SizedBox(width: 14),
              _amountCard(
                'Outstanding',
                '₹${fmt.format(pending.toInt())}',
                AppColors.warning,
                LucideIcons.clock,
                isDark,
              ),
              const SizedBox(width: 14),
              _amountCard(
                'Overdue',
                '$overdue invoices',
                AppColors.error,
                LucideIcons.alertTriangle,
                isDark,
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Filters
          Row(
            children: [
              Expanded(flex: 2, child: _searchField(isDark)),
              const SizedBox(width: 12),
              for (final s in [
                'All',
                'Sent',
                'Paid',
                'Pending',
                'Overdue',
                'Quotation',
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _chip(s, isDark),
                ),
            ],
          ),
          const SizedBox(height: 16),

          // Table
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: isDark ? AppColors.cardDark : Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: filtered.isEmpty
                    ? _buildEmpty()
                    : Column(
                        children: [
                          // Table header
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 14,
                            ),
                            color: AppColors.primary.withValues(alpha: 0.06),
                            child: Row(
                              children: [
                                const Expanded(
                                  flex: 2,
                                  child: Text(
                                    'Invoice No.',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const Expanded(
                                  flex: 3,
                                  child: Text(
                                    'Client',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const Expanded(
                                  flex: 2,
                                  child: Text(
                                    'Amount',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const Expanded(
                                  flex: 2,
                                  child: Text(
                                    'Invoice Date',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const Expanded(
                                  flex: 2,
                                  child: Text(
                                    'Due Date',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const Expanded(
                                  flex: 2,
                                  child: Text(
                                    'Status',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const SizedBox(
                                  width: 80,
                                  child: Text(
                                    'Actions',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: ListView.builder(
                              itemCount: filtered.length,
                              itemBuilder: (ctx, i) {
                                final inv = filtered[i];
                                return _buildRow(inv, i, isDark, fmt);
                              },
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(InvoiceModel inv, int index, bool isDark, NumberFormat fmt) {
    final statusColor = _statusColor(inv.status);
    final isOverdue = inv.status == 'Overdue';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: index % 2 == 0
            ? Colors.transparent
            : (isDark
                  ? Colors.white.withValues(alpha: 0.02)
                  : Colors.grey.withValues(alpha: 0.02)),
        border: Border(
          bottom: BorderSide(color: Colors.grey.withValues(alpha: 0.1)),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              inv.invoiceNumber,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  inv.clientName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                Text(
                  inv.companyName,
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              '₹${fmt.format(inv.amount.toInt())}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.success,
                fontSize: 14,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              DateFormat('d MMM yyyy').format(inv.invoiceDate),
              style: const TextStyle(fontSize: 13),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              DateFormat('d MMM yyyy').format(inv.dueDate),
              style: TextStyle(
                fontSize: 13,
                color: isOverdue ? AppColors.error : null,
                fontWeight: isOverdue ? FontWeight.bold : null,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    inv.status,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 80,
            child: Row(
              children: [
                _iconBtn(
                  LucideIcons.checkCircle,
                  AppColors.success,
                  () => ref
                      .read(invoicesProvider.notifier)
                      .updateStatus(inv.id, 'Paid'),
                ),
                const SizedBox(width: 6),
                _iconBtn(
                  LucideIcons.trash2,
                  AppColors.error,
                  () async {
                    final confirmed = await showDeleteConfirmationDialog(
                      context,
                      title: 'Delete Invoice',
                      message: 'Are you sure you want to delete Invoice ${inv.invoiceNumber}? This action cannot be undone.',
                    );
                    if (confirmed == true) {
                      ref.read(invoicesProvider.notifier).delete(inv.id);
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Paid':
        return AppColors.success;
      case 'Sent':
        return AppColors.primary;
      case 'Overdue':
        return AppColors.error;
      case 'Quotation':
        return AppColors.secondary;
      default:
        return AppColors.warning;
    }
  }

  Widget _amountCard(
    String label,
    String value,
    Color color,
    IconData icon,
    bool isDark,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? AppColors.cardDark : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.2)),
          boxShadow: [
            BoxShadow(color: color.withValues(alpha: 0.07), blurRadius: 10),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _searchField(bool isDark) {
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
      ),
      child: TextField(
        onChanged: (v) => setState(() => _search = v),
        decoration: const InputDecoration(
          hintText: 'Search invoices...',
          prefixIcon: Icon(LucideIcons.search, size: 18),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }

  Widget _chip(String status, bool isDark) {
    final selected = _filterStatus == status;
    final color = _statusColor(status == 'All' ? '' : status);
    return GestureDetector(
      onTap: () => setState(() => _filterStatus = status),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? (status == 'All' ? AppColors.primary : color).withValues(
                  alpha: 0.12,
                )
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? (status == 'All' ? AppColors.primary : color)
                : Colors.grey.withValues(alpha: 0.25),
          ),
        ),
        child: Text(
          status,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            color: selected
                ? (status == 'All' ? AppColors.primary : color)
                : Colors.grey,
          ),
        ),
      ),
    );
  }

  Widget _iconBtn(IconData icon, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 14, color: color),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(LucideIcons.fileText, size: 80, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            'No invoices found',
            style: TextStyle(fontSize: 18, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  void _showAddDialog(BuildContext context) {
    final invNumC = TextEditingController(
      text:
          'INV-${(50000 + DateTime.now().millisecond).toString().substring(0, 5)}',
    );
    final clientC = TextEditingController();
    final companyC = TextEditingController();
    final amountC = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showWorkspaceDialog(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Container(
          width: 480,
          padding: const EdgeInsets.all(32),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        LucideIcons.fileText,
                        color: AppColors.primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Text(
                      'Create Invoice',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(LucideIcons.x),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _fld('Invoice Number', invNumC, LucideIcons.hash),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _fld('Client Name', clientC, LucideIcons.user),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _fld('Company', companyC, LucideIcons.building2),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _fld(
                  'Amount (₹)',
                  amountC,
                  LucideIcons.indianRupee,
                  isNum: true,
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          foregroundColor: isDark ? Colors.white70 : const Color(0xFF475569),
                          side: BorderSide(
                            color: isDark ? Colors.white70 : const Color(0xFF475569),
                            width: 1.0,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          if (formKey.currentState?.validate() ?? false) {
                            ref
                                .read(invoicesProvider.notifier)
                                .add(
                                  InvoiceModel(
                                    id: DateTime.now().millisecondsSinceEpoch
                                        .toString(),
                                    invoiceNumber: invNumC.text,
                                    leadId: '',
                                    leadName: clientC.text,
                                    clientName: clientC.text,
                                    companyName: companyC.text,
                                    amount: double.tryParse(amountC.text) ?? 0,
                                    status: 'Sent',
                                    invoiceDate: DateTime.now(),
                                    dueDate: DateTime.now().add(
                                      const Duration(days: 30),
                                    ),
                                    createdAt: DateTime.now(),
                                  ),
                                );
                            Navigator.pop(ctx);
                          }
                        },
                        icon: Icon(LucideIcons.fileText, size: 18, color: isDark ? Colors.white : const Color(0xFF0F172A)),
                        label: Text('Create Invoice', style: TextStyle(color: isDark ? Colors.white : const Color(0xFF0F172A), fontWeight: FontWeight.w600)),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                          side: BorderSide(
                            color: isDark ? Colors.white70 : const Color(0xFF475569),
                            width: 1.0,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        );
      },
    );
  }

  Widget _fld(
    String label,
    TextEditingController c,
    IconData icon, {
    bool isNum = false,
  }) {
    return TextFormField(
      controller: c,
      keyboardType: isNum ? TextInputType.number : null,
      validator: (v) => (v?.isEmpty ?? true) ? 'Required' : null,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 18),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
    );
  }
}
