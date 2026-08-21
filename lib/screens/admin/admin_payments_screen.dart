import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';
import '../../models/payment_model.dart';
import 'package:project_office/utils/workspace_utils.dart';

import '../../mock/demo_finance.dart';

// ---- Provider ----
final paymentsProvider =
    StateNotifierProvider<PaymentsNotifier, List<PaymentModel>>((ref) {
      return PaymentsNotifier();
    });

class PaymentsNotifier extends StateNotifier<List<PaymentModel>> {
  PaymentsNotifier() : super(_dummyPayments);

  void addPaymentEntry(String id, PaymentHistoryEntry entry) {
    state = state.map((p) {
      if (p.id == id) {
        final newReceived = p.receivedAmount + entry.amount;
        final newStatus = newReceived >= p.totalAmount
            ? 'Paid'
            : 'PartiallyPaid';
        return PaymentModel(
          id: p.id,
          invoiceNumber: p.invoiceNumber,
          invoiceId: p.invoiceId,
          leadId: p.leadId,
          clientName: p.clientName,
          companyName: p.companyName,
          totalAmount: p.totalAmount,
          receivedAmount: newReceived.clamp(0, p.totalAmount),
          status: newStatus,
          paymentHistory: [...p.paymentHistory, entry],
          createdAt: p.createdAt,
        );
      }
      return p;
    }).toList();
  }

  void add(PaymentModel p) => state = [p, ...state];
}

final _dummyPayments = DemoFinanceData.payments;

class AdminPaymentsScreen extends ConsumerStatefulWidget {
  final String? targetId;

  const AdminPaymentsScreen({super.key, this.targetId});

  @override
  ConsumerState<AdminPaymentsScreen> createState() =>
      _AdminPaymentsScreenState();
}

class _AdminPaymentsScreenState extends ConsumerState<AdminPaymentsScreen> {
  String _filterStatus = 'All';
  String _search = '';
  PaymentModel? _selected;
  String? _processedTargetId;

  @override
  void initState() {
    super.initState();
    _checkTargetId();
  }

  @override
  void didUpdateWidget(covariant AdminPaymentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkTargetId();
  }

  void _checkTargetId() {
    final targetId = widget.targetId;
    if (targetId != null && targetId.isNotEmpty && targetId != _processedTargetId) {
      _processedTargetId = targetId;
      _filterStatus = 'All';
      _search = '';

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final payments = ref.read(paymentsProvider);
        if (payments.isNotEmpty) {
          final target = payments.firstWhere(
            (p) => p.id == targetId || p.invoiceNumber.toLowerCase() == targetId.toLowerCase(),
            orElse: () => payments.first,
          );
          setState(() => _selected = target);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final payments = ref.watch(paymentsProvider);
    final fmt = NumberFormat('#,##,###', 'en_IN');

    final filtered = payments.where((p) {
      final matchStatus = _filterStatus == 'All' || p.status == _filterStatus;
      final matchSearch =
          p.invoiceNumber.toLowerCase().contains(_search.toLowerCase()) ||
          p.clientName.toLowerCase().contains(_search.toLowerCase());
      return matchStatus && matchSearch;
    }).toList();

    // Totals
    final totalReceived = payments.fold<double>(
      0,
      (s, p) => s + p.receivedAmount,
    );
    final totalPending = payments.fold<double>(
      0,
      (s, p) => s + p.pendingAmount,
    );
    final totalAmount = payments.fold<double>(0, (s, p) => s + p.totalAmount);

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
                    'Payments',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Track payment receipts and outstanding balances.',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              ),
              const Spacer(),
            ],
          ),
          const SizedBox(height: 20),

          // Summary
          Row(
            children: [
              _summaryTile(
                'Total Invoiced',
                '₹${fmt.format(totalAmount.toInt())}',
                AppColors.primary,
                LucideIcons.fileText,
                isDark,
              ),
              const SizedBox(width: 14),
              _summaryTile(
                'Received',
                '₹${fmt.format(totalReceived.toInt())}',
                AppColors.success,
                LucideIcons.circleCheck,
                isDark,
              ),
              const SizedBox(width: 14),
              _summaryTile(
                'Pending',
                '₹${fmt.format(totalPending.toInt())}',
                AppColors.warning,
                LucideIcons.clock,
                isDark,
              ),
              const SizedBox(width: 14),
              // Collection progress
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.cardDark : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Collection Rate',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            '${totalAmount > 0 ? (totalReceived / totalAmount * 100).toInt() : 0}%',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: AppColors.success,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: totalAmount > 0
                              ? (totalReceived / totalAmount).clamp(0.0, 1.0)
                              : 0,
                          minHeight: 10,
                          backgroundColor: Colors.grey.withValues(alpha: 0.15),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColors.success,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Filter row
          Row(
            children: [
              Expanded(flex: 2, child: _searchField(isDark)),
              const SizedBox(width: 12),
              for (final s in ['All', 'Paid', 'PartiallyPaid', 'Pending'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _chip(s, isDark),
                ),
            ],
          ),
          const SizedBox(height: 16),

          // Main content: list + detail panel
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // List
                Expanded(
                  flex: 2,
                  child: filtered.isEmpty
                      ? _buildEmpty()
                      : ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (ctx, i) =>
                              _buildPaymentCard(filtered[i], isDark, fmt),
                        ),
                ),
                // Detail panel
                if (_selected != null) ...[
                  const SizedBox(width: 16),
                  SizedBox(
                    width: 340,
                    child: _buildDetailPanel(_selected!, isDark, fmt),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentCard(PaymentModel p, bool isDark, NumberFormat fmt) {
    final statusColor = p.status == 'Paid'
        ? AppColors.success
        : p.status == 'PartiallyPaid'
        ? AppColors.warning
        : AppColors.error;
    final progress = p.totalAmount > 0 ? p.receivedAmount / p.totalAmount : 0.0;
    final isSelected = _selected?.id == p.id;

    return GestureDetector(
      onTap: () => setState(() => _selected = _selected?.id == p.id ? null : p),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: isDark ? AppColors.cardDark : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? AppColors.primary
                : statusColor.withValues(alpha: 0.2),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    LucideIcons.receipt,
                    color: AppColors.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.invoiceNumber,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        p.clientName,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    p.status == 'PartiallyPaid' ? 'Partially Paid' : p.status,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade500,
                        ),
                      ),
                      Text(
                        '₹${fmt.format(p.totalAmount.toInt())}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Received',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade500,
                        ),
                      ),
                      Text(
                        '₹${fmt.format(p.receivedAmount.toInt())}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: AppColors.success,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pending',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade500,
                        ),
                      ),
                      Text(
                        '₹${fmt.format(p.pendingAmount.toInt())}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: p.pendingAmount > 0
                              ? AppColors.error
                              : Colors.grey,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                minHeight: 7,
                backgroundColor: Colors.grey.withValues(alpha: 0.15),
                valueColor: AlwaysStoppedAnimation<Color>(statusColor),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailPanel(PaymentModel p, bool isDark, NumberFormat fmt) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Payment Details',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(LucideIcons.x, size: 18),
                onPressed: () => setState(() => _selected = null),
              ),
            ],
          ),
          const Divider(height: 20),
          Text(
            p.invoiceNumber,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            p.clientName,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          Text(
            p.companyName,
            style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
          ),
          const SizedBox(height: 16),
          _detailRow(fmt, 'Total Amount', p.totalAmount, AppColors.primary),
          _detailRow(fmt, 'Received', p.receivedAmount, AppColors.success),
          _detailRow(
            fmt,
            'Pending',
            p.pendingAmount,
            p.pendingAmount > 0 ? AppColors.error : AppColors.success,
          ),
          const SizedBox(height: 16),
          const Text(
            'Payment History',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (p.paymentHistory.isEmpty)
            Text(
              'No payments received yet.',
              style: TextStyle(color: Colors.grey.shade400, fontSize: 13),
            )
          else
            ...p.paymentHistory.map(
              (e) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.success.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.circleCheck,
                      size: 16,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '₹${fmt.format(e.amount.toInt())} via ${e.method}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            DateFormat('d MMM yyyy').format(e.date),
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          if (p.status != 'Paid')
            ElevatedButton.icon(
              onPressed: () => _showAddPaymentDialog(context, p, fmt),
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text('Add Payment'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _detailRow(
    NumberFormat fmt,
    String label,
    double amount,
    Color color,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
          ),
          Text(
            '₹${fmt.format(amount.toInt())}',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryTile(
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
            BoxShadow(color: color.withValues(alpha: 0.07), blurRadius: 8),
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
                      fontSize: 15,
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
    return SizedBox(
      height: 42,
      child: TextField(
        onChanged: (v) => setState(() => _search = v),
        style: TextStyle(
          fontSize: 14,
          color: isDark ? Colors.white : Colors.black,
        ),
        decoration: InputDecoration(
          hintText: 'Search payments...',
          prefixIcon: const Icon(LucideIcons.search, size: 18),
          filled: true,
          fillColor: isDark ? AppColors.surfaceDark : Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 0),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.withValues(alpha: 0.2)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.withValues(alpha: 0.2)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
          ),
        ),
      ),
    );
  }

  Widget _chip(String status, bool isDark) {
    final selected = _filterStatus == status;
    final colors = {
      'Paid': AppColors.success,
      'PartiallyPaid': AppColors.warning,
      'Pending': AppColors.error,
    };
    final color = colors[status] ?? AppColors.primary;
    return GestureDetector(
      onTap: () => setState(() {
        _filterStatus = status;
        _selected = null;
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? color : Colors.grey.withValues(alpha: 0.25),
          ),
        ),
        child: Text(
          status == 'PartiallyPaid' ? 'Partial' : status,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            color: selected ? color : Colors.grey,
          ),
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(LucideIcons.receipt, size: 80, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            'No payments found',
            style: TextStyle(fontSize: 18, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  void _showAddPaymentDialog(
    BuildContext context,
    PaymentModel p,
    NumberFormat fmt,
  ) {
    final amountC = TextEditingController();
    String method = 'Bank Transfer';
    final formKey = GlobalKey<FormState>();

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Container(
            width: 400,
            padding: const EdgeInsets.all(28),
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        LucideIcons.indianRupee,
                        color: AppColors.success,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'Add Payment',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(LucideIcons.x, size: 16),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.clock,
                          size: 14,
                          color: AppColors.warning,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Pending: ₹${fmt.format(p.pendingAmount.toInt())}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.warning,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: amountC,
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      if (v?.isEmpty ?? true) return 'Required';
                      final amt = double.tryParse(v!) ?? 0;
                      if (amt <= 0) return 'Enter valid amount';
                      if (amt > p.pendingAmount) {
                        return 'Cannot exceed pending amount';
                      }
                      return null;
                    },
                    decoration: InputDecoration(
                      labelText: 'Amount (₹)',
                      prefixIcon: const Icon(LucideIcons.indianRupee, size: 18),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: method,
                    decoration: InputDecoration(
                      labelText: 'Payment Method',
                      prefixIcon: const Icon(LucideIcons.creditCard, size: 18),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                    ),
                    items: ['Bank Transfer', 'Cash', 'Cheque', 'UPI', 'Card']
                        .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                        .toList(),
                    onChanged: (v) => setS(() => method = v ?? method),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: () {
                      if (formKey.currentState?.validate() ?? false) {
                        final amount = double.tryParse(amountC.text) ?? 0;
                        ref
                            .read(paymentsProvider.notifier)
                            .addPaymentEntry(
                              p.id,
                              PaymentHistoryEntry(
                                date: DateTime.now(),
                                amount: amount,
                                method: method,
                              ),
                            );
                        // Refresh the selected payment
                        setState(
                          () => _selected = ref
                              .read(paymentsProvider)
                              .firstWhere((pm) => pm.id == p.id),
                        );
                        Navigator.pop(ctx);
                      }
                    },
                    icon: const Icon(LucideIcons.check, size: 16),
                    label: const Text('Confirm Payment'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
