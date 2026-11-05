import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';

import '../../models/quotation_model.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';
import '../../theme/app_colors.dart';
import 'package:project_office/utils/workspace_utils.dart';

import '../../mock/demo_finance.dart';

// ---- Local state provider ----
final quotationsProvider =
    StateNotifierProvider<QuotationsNotifier, List<QuotationModel>>((ref) {
      return QuotationsNotifier();
    });

class QuotationsNotifier extends StateNotifier<List<QuotationModel>> {
  QuotationsNotifier() : super(_dummyQuotations);

  void add(QuotationModel q) => state = [q, ...state];
  void updateStatus(String id, String status) {
    state = state
        .map(
          (q) => q.id == id
              ? q.copyWith(status: status, lastUpdated: DateTime.now())
              : q,
        )
        .toList();
  }

  void delete(String id) => state = state.where((q) => q.id != id).toList();
}

final _dummyQuotations = DemoFinanceData.quotations;

class AdminQuotationsScreen extends ConsumerStatefulWidget {
  const AdminQuotationsScreen({super.key});

  @override
  ConsumerState<AdminQuotationsScreen> createState() =>
      _AdminQuotationsScreenState();
}

class _AdminQuotationsScreenState extends ConsumerState<AdminQuotationsScreen> {
  String _filterStatus = 'All';
  String _search = '';
  final _statuses = ['All', 'Pending', 'Approved', 'Rejected', 'SendChanges'];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final quotations = ref.watch(quotationsProvider);
    final fmt = NumberFormat('#,##,###', 'en_IN');

    final filtered = quotations.where((q) {
      final matchStatus = _filterStatus == 'All' || q.status == _filterStatus;
      final matchSearch =
          q.quotationNumber.toLowerCase().contains(_search.toLowerCase()) ||
          q.clientName.toLowerCase().contains(_search.toLowerCase()) ||
          q.companyName.toLowerCase().contains(_search.toLowerCase());
      return matchStatus && matchSearch;
    }).toList();

    // Stats
    final total = quotations.length;
    final pending = quotations.where((q) => q.status == 'Pending').length;
    final approved = quotations.where((q) => q.status == 'Approved').length;
    final rejected = quotations.where((q) => q.status == 'Rejected').length;
    final totalValue = quotations.fold<double>(0, (s, q) => s + q.amount);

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
                    'Quotations',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Manage client quotations, approvals, and win/loss status.',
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
                icon: Icon(LucideIcons.filePlus, size: 18, color: isDark ? Colors.white : const Color(0xFF0F172A)),
                label: Text('New Quotation', style: TextStyle(color: isDark ? Colors.white : const Color(0xFF0F172A), fontWeight: FontWeight.w600)),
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

          // Stats
          Row(
            children: [
              _statCard(
                'Total',
                '$total',
                AppColors.primary,
                LucideIcons.fileText,
                isDark,
              ),
              const SizedBox(width: 14),
              _statCard(
                'Pending',
                '$pending',
                AppColors.warning,
                LucideIcons.clock,
                isDark,
              ),
              const SizedBox(width: 14),
              _statCard(
                'Approved',
                '$approved',
                AppColors.success,
                LucideIcons.checkCircle,
                isDark,
              ),
              const SizedBox(width: 14),
              _statCard(
                'Rejected',
                '$rejected',
                AppColors.error,
                LucideIcons.xCircle,
                isDark,
              ),
              const SizedBox(width: 14),
              _statCard(
                'Total Value',
                '₹${fmt.format(totalValue.toInt())}',
                AppColors.info,
                LucideIcons.indianRupee,
                isDark,
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Filter row
          Row(
            children: [
              Expanded(flex: 2, child: _searchField(isDark)),
              const SizedBox(width: 12),
              ..._statuses.map(
                (s) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _filterChip(s, isDark),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // List
          Expanded(
            child: filtered.isEmpty
                ? _buildEmpty()
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (ctx, i) =>
                        _buildQuotationCard(filtered[i], isDark, fmt),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _statCard(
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
            BoxShadow(
              color: color.withValues(alpha: 0.07),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 18,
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
          hintText: 'Search quotations...',
          prefixIcon: Icon(LucideIcons.search, size: 18),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }

  Widget _filterChip(String status, bool isDark) {
    final selected = _filterStatus == status;
    final color = _statusColor(status == 'All' ? '' : status);
    return GestureDetector(
      onTap: () => setState(() => _filterStatus = status),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? (status == 'All' ? AppColors.primary : color).withValues(
                  alpha: 0.15,
                )
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? (status == 'All' ? AppColors.primary : color)
                : Colors.grey.withValues(alpha: 0.3),
          ),
        ),
        child: Text(
          status,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            color: selected
                ? (status == 'All' ? AppColors.primary : color)
                : (isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight),
          ),
        ),
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Approved':
        return AppColors.success;
      case 'Rejected':
        return AppColors.error;
      case 'SendChanges':
        return AppColors.warning;
      default:
        return AppColors.info;
    }
  }

  IconData _statusIcon(String status) {
    switch (status) {
      case 'Approved':
        return LucideIcons.checkCircle;
      case 'Rejected':
        return LucideIcons.xCircle;
      case 'SendChanges':
        return LucideIcons.alertCircle;
      default:
        return LucideIcons.clock;
    }
  }

  Widget _buildQuotationCard(QuotationModel q, bool isDark, NumberFormat fmt) {
    final statusColor = _statusColor(q.status);
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: statusColor.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showDetailDialog(context, q, isDark, fmt),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              // Left accent
              Container(
                width: 4,
                height: 70,
                decoration: BoxDecoration(
                  color: statusColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 16),
              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            q.quotationNumber,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: AppColors.primary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _statusIcon(q.status),
                                size: 12,
                                color: statusColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                q.status,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: statusColor,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      q.clientName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      q.companyName,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                    ),
                    Text(
                      q.description,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              // Amount & Date
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '₹${fmt.format(q.amount.toInt())}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.success,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        LucideIcons.calendar,
                        size: 12,
                        color: Colors.grey,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        DateFormat('d MMM yyyy').format(q.date),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Valid till: ${DateFormat('d MMM').format(q.validTill)}',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade400),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'By: ${q.assignedTo}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              // Actions
              Column(
                children: [
                  _iconBtn(
                    LucideIcons.eye,
                    Colors.grey,
                    () => _showDetailDialog(context, q, isDark, fmt),
                  ),
                  const SizedBox(height: 8),
                  _iconBtn(
                    LucideIcons.trash2,
                    AppColors.error,
                    () async {
                      final confirmed = await showDeleteConfirmationDialog(
                        context,
                        title: 'Delete Quotation',
                        message: 'Are you sure you want to delete quotation for ${q.clientName}? This action cannot be undone.',
                      );
                      if (confirmed == true) {
                        ref.read(quotationsProvider.notifier).delete(q.id);
                      }
                    },
                  ),
                ],
              ),
            ],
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
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 16, color: color),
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
            'No quotations found',
            style: TextStyle(
              fontSize: 18,
              color: Colors.grey.shade500,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  void _showDetailDialog(
    BuildContext context,
    QuotationModel q,
    bool isDark,
    NumberFormat fmt,
  ) {
    showWorkspaceDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Container(
          width: 520,
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    LucideIcons.fileText,
                    color: AppColors.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    q.quotationNumber,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(LucideIcons.x),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const Divider(height: 24),
              _detailRow('Client', q.clientName),
              _detailRow('Company', q.companyName),
              _detailRow('Amount', '₹${fmt.format(q.amount.toInt())}'),
              _detailRow('Date', DateFormat('d MMM yyyy').format(q.date)),
              _detailRow(
                'Valid Till',
                DateFormat('d MMM yyyy').format(q.validTill),
              ),
              _detailRow('Description', q.description),
              _detailRow('Assigned To', q.assignedTo),
              if (q.lastUpdated != null)
                _detailRow(
                  'Last Updated',
                  DateFormat('d MMM yyyy, hh:mm a').format(q.lastUpdated!),
                ),
              const SizedBox(height: 16),
              Text(
                'Update Status:',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _statusBtn(
                    ctx,
                    q,
                    'Approved',
                    AppColors.success,
                    LucideIcons.checkCircle,
                  ),
                  const SizedBox(width: 10),
                  _statusBtn(
                    ctx,
                    q,
                    'Rejected',
                    AppColors.error,
                    LucideIcons.xCircle,
                  ),
                  const SizedBox(width: 10),
                  _statusBtn(
                    ctx,
                    q,
                    'SendChanges',
                    AppColors.warning,
                    LucideIcons.alertCircle,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.grey,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusBtn(
    BuildContext ctx,
    QuotationModel q,
    String status,
    Color color,
    IconData icon,
  ) {
    return Expanded(
      child: ElevatedButton.icon(
        onPressed: () {
          ref.read(quotationsProvider.notifier).updateStatus(q.id, status);
          Navigator.pop(ctx);
        },
        icon: Icon(icon, size: 16),
        label: Text(
          status == 'SendChanges' ? 'Send Changes' : status,
          style: const TextStyle(fontSize: 12),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }

  void _showAddDialog(BuildContext context) {
    final qNumC = TextEditingController(
      text:
          'QT-${(50000 + DateTime.now().millisecond).toString().substring(0, 5)}',
    );
    final clientC = TextEditingController();
    final companyC = TextEditingController();
    final amountC = TextEditingController();
    final descC = TextEditingController();
    final assignedC = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showWorkspaceDialog(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Container(
          width: 520,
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
                        LucideIcons.filePlus,
                        color: AppColors.primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Text(
                      'New Quotation',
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
                const SizedBox(height: 24),
                _addField('Quotation Number', qNumC, LucideIcons.hash),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _addField(
                        'Client Name',
                        clientC,
                        LucideIcons.user,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _addField(
                        'Company',
                        companyC,
                        LucideIcons.building2,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _addField(
                        'Amount (₹)',
                        amountC,
                        LucideIcons.indianRupee,
                        isNumber: true,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _addField(
                        'Assigned To',
                        assignedC,
                        LucideIcons.user,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: descC,
                  maxLines: 3,
                  validator: (v) => (v?.isEmpty ?? true) ? 'Required' : null,
                  decoration: InputDecoration(
                    labelText: 'Description',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.all(16),
                  ),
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
                                .read(quotationsProvider.notifier)
                                .add(
                                  QuotationModel(
                                    id: DateTime.now().millisecondsSinceEpoch
                                        .toString(),
                                    quotationNumber: qNumC.text,
                                    leadId: '',
                                    leadName: clientC.text,
                                    clientName: clientC.text,
                                    companyName: companyC.text,
                                    amount: double.tryParse(amountC.text) ?? 0,
                                    date: DateTime.now(),
                                    validTill: DateTime.now().add(
                                      const Duration(days: 30),
                                    ),
                                    description: descC.text,
                                    status: 'Pending',
                                    assignedTo: assignedC.text,
                                    createdAt: DateTime.now(),
                                  ),
                                );
                            Navigator.pop(ctx);
                          }
                        },
                        icon: Icon(LucideIcons.filePlus, size: 18, color: isDark ? Colors.white : const Color(0xFF0F172A)),
                        label: Text('Create Quotation', style: TextStyle(color: isDark ? Colors.white : const Color(0xFF0F172A), fontWeight: FontWeight.w600)),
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

  Widget _addField(
    String label,
    TextEditingController c,
    IconData icon, {
    bool isNumber = false,
  }) {
    return TextFormField(
      controller: c,
      keyboardType: isNumber ? TextInputType.number : null,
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
