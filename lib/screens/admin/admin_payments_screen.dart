import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';
import 'package:project_office/widgets/common/custom_overlay_dropdown.dart';
import '../../theme/app_colors.dart';
import '../../models/ledger_models.dart';
import '../../models/project_model.dart';
import '../../providers/payment_ledger_provider.dart';
import '../../services/project_service.dart';
import '../../services/api_config.dart';
import '../../utils/workspace_utils.dart';

class AdminPaymentsScreen extends ConsumerStatefulWidget {
  final String? targetId;

  const AdminPaymentsScreen({super.key, this.targetId});

  @override
  ConsumerState<AdminPaymentsScreen> createState() =>
      _AdminPaymentsScreenState();
}

class _AdminPaymentsScreenState extends ConsumerState<AdminPaymentsScreen> {
  String _filterStatus = 'All'; // All, Receivable, Received, Partial, Overdue
  String _search = '';
  String?
      _filterPaymentMode; // null = all, or Bank Transfer, UPI, Cash, Cheque, Card
  String? _processedTargetId;

  @override
  void initState() {
    super.initState();
    _checkTargetId();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(paymentKhataProvider.notifier).loadInitialData();
      }
    });
  }

  @override
  void didUpdateWidget(covariant AdminPaymentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkTargetId();
  }

  void _checkTargetId() {
    final targetId = widget.targetId;
    if (targetId != null &&
        targetId.isNotEmpty &&
        targetId != _processedTargetId) {
      _processedTargetId = targetId;
      _filterStatus = 'All';
      _search = '';

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final state = ref.read(paymentKhataProvider);
        if (state.parties.isNotEmpty) {
          final target = state.parties.firstWhere(
            (p) =>
                p.id.toString() == targetId ||
                p.name.toLowerCase() == targetId.toLowerCase() ||
                (p.companyName != null &&
                    p.companyName!
                        .toLowerCase()
                        .contains(targetId.toLowerCase())),
            orElse: () => state.parties.first,
          );
          ref.read(paymentKhataProvider.notifier).selectParty(target.id);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final khataState = ref.watch(paymentKhataProvider);
    final fmt = NumberFormat('#,##,###', 'en_IN');

    // Filter parties list
    final filteredParties = khataState.parties.where((p) {
      // Status filter
      bool matchStatus = true;
      if (_filterStatus == 'Receivable') {
        matchStatus = p.balance > 0;
      } else if (_filterStatus == 'Received') {
        matchStatus = p.balance <= 0 && p.totalReceived > 0;
      } else if (_filterStatus == 'Partial') {
        matchStatus = p.totalReceived > 0 && p.balance > 0;
      } else if (_filterStatus == 'Overdue') {
        matchStatus = p.balance > 0;
      }

      // Search filter
      bool matchSearch = true;
      if (_search.trim().isNotEmpty) {
        final q = _search.trim().toLowerCase();
        final matchName = p.name.toLowerCase().contains(q);
        final matchCompany = p.companyName?.toLowerCase().contains(q) ?? false;
        final matchPhone = p.phone?.toLowerCase().contains(q) ?? false;
        final matchProject = p.projectName?.toLowerCase().contains(q) ?? false;
        matchSearch = matchName || matchCompany || matchPhone || matchProject;
      }

      return matchStatus && matchSearch;
    }).toList();

    Party? selectedParty;
    if (khataState.selectedPartyId != null) {
      try {
        selectedParty = khataState.parties.firstWhere(
          (p) => p.id == khataState.selectedPartyId,
        );
      } catch (_) {
        selectedParty =
            filteredParties.isNotEmpty ? filteredParties.first : null;
      }
    } else if (filteredParties.isNotEmpty) {
      selectedParty = filteredParties.first;
    }

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Header
            _buildHeader(context, isDark),
            const SizedBox(height: 18),

            // Summary Cards
            _buildSummaryRow(khataState.summary, fmt, isDark),
            const SizedBox(height: 18),

            // Filters & Search Bar
            _buildFilterRow(isDark),
            const SizedBox(height: 16),

            // Main Content Area (Split Master-Detail)
            Expanded(
              child: khataState.isLoading
                  ? _buildLoadingState(isDark)
                  : khataState.errorMessage != null &&
                          khataState.parties.isEmpty
                      ? _buildErrorState(khataState.errorMessage!, isDark)
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Left: Client / Party Ledger List
                            Expanded(
                              flex: 5,
                              child: filteredParties.isEmpty
                                  ? _buildEmptyClients(isDark)
                                  : ListView.separated(
                                      itemCount: filteredParties.length,
                                      separatorBuilder: (_, __) =>
                                          const SizedBox(height: 10),
                                      itemBuilder: (ctx, i) {
                                        final party = filteredParties[i];
                                        return _buildPartyCard(
                                          party: party,
                                          isSelected:
                                              selectedParty?.id == party.id,
                                          isDark: isDark,
                                          fmt: fmt,
                                        );
                                      },
                                    ),
                            ),
                            const SizedBox(width: 18),

                            // Right: Selected Client Khata Statement
                            Expanded(
                              flex: 7,
                              child: selectedParty == null
                                  ? _buildEmptySelection(isDark)
                                  : _buildSelectedPartyKhata(
                                      selectedParty,
                                      khataState,
                                      isDark,
                                      fmt,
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

  // ─── Header ─────────────────────────────────────────────────────────────
  Widget _buildHeader(BuildContext context, bool isDark) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(LucideIcons.bookOpenCheck,
              color: AppColors.primary, size: 22),
        ),
        const SizedBox(width: 14),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Payments & Client Khata',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 22,
                  ),
            ),
            const SizedBox(height: 2),
            Text(
              'Real business ledger, payment receipts, outstanding balances, and audit records.',
              style: TextStyle(
                fontSize: 13,
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
          ],
        ),
        const Spacer(),
        // Refresh button
        IconButton(
          onPressed: () =>
              ref.read(paymentKhataProvider.notifier).loadInitialData(),
          tooltip: 'Refresh Payments & Khata',
          icon: const Icon(LucideIcons.refreshCw, size: 16),
          style: IconButton.styleFrom(
            padding: const EdgeInsets.all(10),
            side: BorderSide(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.15)
                  : Colors.grey.shade300,
            ),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(width: 8),
        // Sync from projects button
        OutlinedButton.icon(
          onPressed: () async {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Syncing parties from active projects...'),
                duration: Duration(seconds: 1),
              ),
            );
            await ref.read(paymentKhataProvider.notifier).syncFromProjects();
          },
          icon: const Icon(LucideIcons.refreshCw, size: 14),
          label: const Text('Sync Projects', style: TextStyle(fontSize: 13)),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            side: BorderSide(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.15)
                  : Colors.grey.shade300,
            ),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(width: 10),
        ElevatedButton.icon(
          onPressed: () => _showAddClientDialog(context),
          icon: Icon(
            LucideIcons.userPlus,
            size: 15,
            color: isDark ? AppColors.primaryLight : AppColors.primary,
          ),
          label: Text(
            'Add Client',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: isDark ? AppColors.primaryLight : AppColors.primary,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor:
                isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
            foregroundColor:
                isDark ? AppColors.primaryLight : AppColors.primary,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            side: BorderSide(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
            ),
            elevation: 0,
          ),
        ),
      ],
    );
  }

  // ─── Summary Cards ───────────────────────────────────────────────────────
  Widget _buildSummaryRow(
      FinanceSummary summary, NumberFormat fmt, bool isDark) {
    return Row(
      children: [
        _summaryTile(
          'Total Receivable',
          '₹${fmt.format(summary.totalReceivable.toInt())}',
          const Color(0xFF2563EB),
          LucideIcons.wallet,
          isDark,
        ),
        const SizedBox(width: 12),
        _summaryTile(
          'Received This Month',
          '₹${fmt.format(summary.receivedThisMonth.toInt())}',
          const Color(0xFF059669),
          LucideIcons.checkCircle2,
          isDark,
        ),
        const SizedBox(width: 12),
        _summaryTile(
          'Outstanding Balance',
          '₹${fmt.format(summary.outstanding.toInt())}',
          const Color(0xFFD97706),
          LucideIcons.clockAlert,
          isDark,
        ),
        const SizedBox(width: 12),
        _summaryTile(
          'Total Transactions',
          '${summary.totalTransactions}',
          const Color(0xFF475569),
          LucideIcons.arrowLeftRight,
          isDark,
        ),
      ],
    );
  }

  Widget _summaryTile(
    String label,
    String value,
    Color color,
    IconData icon,
    bool isDark,
  ) {
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor =
        isDark ? Colors.white.withValues(alpha: 0.08) : Colors.grey.shade200;

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label.toUpperCase(),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color:
                          isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Filter Row ──────────────────────────────────────────────────────────
  Widget _buildFilterRow(bool isDark) {
    return Row(
      children: [
        // Search Input
        Expanded(
          flex: 4,
          child: Container(
            height: 42,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : Colors.grey.shade200,
              ),
            ),
            child: TextField(
              style: const TextStyle(fontSize: 13),
              onChanged: (v) => setState(() => _search = v),
              decoration: InputDecoration(
                hintText: 'Search client, company, project, invoice or UTR...',
                hintStyle: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.grey.shade500 : Colors.grey.shade400,
                ),
                prefixIcon: const Icon(LucideIcons.search, size: 16),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Filter chips
        ...['All', 'Receivable', 'Received', 'Partial', 'Overdue'].map((s) {
          final isSelected = _filterStatus == s;
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: InkWell(
              onTap: () => setState(() => _filterStatus = s),
              borderRadius: BorderRadius.circular(8),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.primary.withValues(alpha: isDark ? 0.12 : 0.04)
                      : (isDark ? const Color(0xFF1E293B) : Colors.white),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSelected
                        ? AppColors.primary.withValues(alpha: isDark ? 0.55 : 0.38)
                        : (isDark
                            ? Colors.white.withValues(alpha: 0.1)
                            : Colors.grey.shade200),
                    width: 1.0,
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.05),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  s,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    height: 1.15,
                    leadingDistribution: TextLeadingDistribution.even,
                    color: isSelected
                        ? (isDark ? Colors.white : AppColors.primary)
                        : (isDark
                            ? Colors.grey.shade300
                            : Colors.grey.shade700),
                  ),
                ),
              ),
            ),
          );
        }),

        const Spacer(),

        // Payment Mode Filter Dropdown
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : Colors.grey.shade200,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String?>(
              value: _filterPaymentMode,
              hint: const Text('All Modes', style: TextStyle(fontSize: 12)),
              icon: const Icon(LucideIcons.chevronDown, size: 14),
              dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              items: const [
                DropdownMenuItem(
                    value: null,
                    child: Text('All Modes', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(
                    value: 'Bank Transfer',
                    child:
                        Text('Bank Transfer', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(
                    value: 'UPI',
                    child: Text('UPI', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(
                    value: 'Cash',
                    child: Text('Cash', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(
                    value: 'Cheque',
                    child: Text('Cheque', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(
                    value: 'Card',
                    child: Text('Card', style: TextStyle(fontSize: 12))),
              ],
              onChanged: (v) => setState(() => _filterPaymentMode = v),
            ),
          ),
        ),
      ],
    );
  }

  // ─── Left List: Party Card ───────────────────────────────────────────────
  Widget _buildPartyCard({
    required Party party,
    required bool isSelected,
    required bool isDark,
    required NumberFormat fmt,
  }) {
    final hasPending = party.balance > 0;
    final isSettled = party.balance <= 0 && party.totalReceived > 0;
    final progress = party.totalBilled > 0
        ? (party.totalReceived / party.totalBilled).clamp(0.0, 1.0)
        : 0.0;

    final cardBg = isSelected
        ? (isDark
            ? AppColors.primary.withValues(alpha: 0.12)
            : AppColors.primary.withValues(alpha: 0.04))
        : (isDark ? const Color(0xFF1E293B) : Colors.white);

    final borderColor = isSelected
        ? AppColors.primary.withValues(alpha: isDark ? 0.55 : 0.38)
        : (isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.grey.shade200);

    return InkWell(
      onTap: () {
        ref.read(paymentKhataProvider.notifier).selectParty(party.id);
      },
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? AppColors.primary.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.02),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Name, Company, and Status Badge
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                  child: Text(
                    party.name.isNotEmpty ? party.name[0].toUpperCase() : 'C',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        party.name,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color:
                              isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (party.companyName != null &&
                          party.companyName!.isNotEmpty)
                        Text(
                          party.companyName!,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark
                                ? Colors.grey.shade400
                                : Colors.grey.shade600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                // Status Badge
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: hasPending
                        ? const Color(0xFFFEF3C7)
                        : isSettled
                            ? const Color(0xFFD1FAE5)
                            : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    hasPending
                        ? '₹${fmt.format(party.balance.toInt())} Due'
                        : isSettled
                            ? 'Settled'
                            : 'No Dues',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: hasPending
                          ? const Color(0xFFB45309)
                          : isSettled
                              ? const Color(0xFF047857)
                              : Colors.grey.shade600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Row 2: Billed vs Received
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Billed: ₹${fmt.format(party.totalBilled.toInt())}',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                  ),
                ),
                Text(
                  'Received: ₹${fmt.format(party.totalReceived.toInt())}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF059669),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            // Progress bar
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.grey.shade200,
                valueColor: AlwaysStoppedAnimation<Color>(
                  isSettled ? const Color(0xFF059669) : AppColors.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Right Detail: Selected Client Khata Statement ────────────────────────
  Widget _buildSelectedPartyKhata(
    Party party,
    PaymentKhataState state,
    bool isDark,
    NumberFormat fmt,
  ) {
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor =
        isDark ? Colors.white.withValues(alpha: 0.08) : Colors.grey.shade200;

    // Filter transactions if mode or search applies
    final txs = state.transactions.where((t) {
      if (_filterPaymentMode != null &&
          t.type == 'GOT' &&
          t.paymentMode != _filterPaymentMode) {
        return false;
      }
      return true;
    }).toList();

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Client Detail Header
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor:
                          AppColors.primary.withValues(alpha: 0.15),
                      child: Text(
                        party.name.isNotEmpty
                            ? party.name[0].toUpperCase()
                            : 'C',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            party.name,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              if (party.companyName != null &&
                                  party.companyName!.isNotEmpty) ...[
                                Text(
                                  party.companyName!,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isDark
                                        ? Colors.grey.shade400
                                        : Colors.grey.shade600,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Text('•',
                                    style: TextStyle(color: Colors.grey)),
                                const SizedBox(width: 8),
                              ],
                              if (party.phone != null &&
                                  party.phone!.isNotEmpty) ...[
                                const Icon(LucideIcons.phone,
                                    size: 12, color: Colors.grey),
                                const SizedBox(width: 4),
                                Text(
                                  party.phone!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.grey.shade400
                                        : Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Action Buttons: Add Bill, Record Payment
                    OutlinedButton.icon(
                      onPressed: () => _showAddInvoiceDialog(context, party),
                      icon: const Icon(LucideIcons.filePlus, size: 14),
                      label: const Text('Add Bill',
                          style: TextStyle(fontSize: 12)),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: () =>
                          _showRecordPaymentDialog(context, party, fmt),
                      icon: const Icon(LucideIcons.plusCircle, size: 15),
                      label: const Text('Record Payment',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                        elevation: 0,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Financial Balance Ribbon
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0F172A)
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _ribbonItem(
                          'Total Billed',
                          '₹${fmt.format(party.totalBilled.toInt())}',
                          AppColors.primary,
                          isDark),
                      Container(
                          height: 24,
                          width: 1,
                          color: Colors.grey.withValues(alpha: 0.3)),
                      _ribbonItem(
                          'Total Received',
                          '₹${fmt.format(party.totalReceived.toInt())}',
                          const Color(0xFF059669),
                          isDark),
                      Container(
                          height: 24,
                          width: 1,
                          color: Colors.grey.withValues(alpha: 0.3)),
                      _ribbonItem(
                          'Net Outstanding',
                          '₹${fmt.format(party.balance.toInt())}',
                          party.balance > 0
                              ? const Color(0xFFD97706)
                              : const Color(0xFF059669),
                          isDark),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Khata Statement Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              children: [
                const Icon(LucideIcons.receiptText,
                    size: 16, color: AppColors.primary),
                const SizedBox(width: 8),
                const Text(
                  'Transaction Ledger Statement',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Text(
                  '${txs.length} Entries',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Transactions List / Table
          Expanded(
            child: state.isLoadingTransactions
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : txs.isEmpty
                    ? _buildEmptyTransactions(isDark)
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: txs.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (ctx, i) {
                          final tx = txs[i];
                          return _buildTransactionRow(tx, isDark, fmt);
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _ribbonItem(String title, String value, Color color, bool isDark) {
    return Column(
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 11,
            color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  // ─── Transaction Item Row ────────────────────────────────────────────────
  Widget _buildTransactionRow(
      LedgerTransaction tx, bool isDark, NumberFormat fmt) {
    final isPayment = tx.type == 'GOT';
    final amountColor = isPayment ? const Color(0xFF059669) : AppColors.primary;
    final rowBg = isDark ? const Color(0xFF0F172A) : Colors.white;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: rowBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.grey.shade200,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Icon
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: amountColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              isPayment ? LucideIcons.arrowDownLeft : LucideIcons.arrowUpRight,
              color: amountColor,
              size: 16,
            ),
          ),
          const SizedBox(width: 12),

          // Date & Mode / Invoice Info
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isPayment ? 'Payment Received' : 'Invoice Billed',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  DateFormat('dd MMM yyyy, hh:mm a').format(tx.transactionDate),
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                ),
              ],
            ),
          ),

          // Reference & Project Info
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (tx.referenceNo != null && tx.referenceNo!.isNotEmpty)
                  Text(
                    'Ref: ${tx.referenceNo}',
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                else if (tx.invoiceReference != null &&
                    tx.invoiceReference!.isNotEmpty)
                  Text(
                    'Inv: ${tx.invoiceReference}',
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                if (tx.paymentMode != null && tx.paymentMode!.isNotEmpty)
                  Text(
                    'Mode: ${tx.paymentMode}',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                  ),
                if (tx.description != null && tx.description!.isNotEmpty)
                  Text(
                    tx.description!,
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade400),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),

          // Proof Attachment button if any
          if (tx.attachmentUrl != null && tx.attachmentUrl!.isNotEmpty) ...[
            IconButton(
              icon: const Icon(LucideIcons.paperclip,
                  size: 16, color: AppColors.primary),
              tooltip: 'View Receipt Proof',
              onPressed: () =>
                  _showReceiptPreviewDialog(context, tx.attachmentUrl!),
            ),
          ],

          const SizedBox(width: 10),

          // Amount Badge
          Text(
            '${isPayment ? '+' : '-'}₹${fmt.format(tx.amount.toInt())}',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: amountColor,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Record Payment Dialog ───────────────────────────────────────────────
  void _showRecordPaymentDialog(
    BuildContext context,
    Party party,
    NumberFormat fmt,
  ) {
    final amountC = TextEditingController(
      text: party.balance > 0 ? party.balance.toStringAsFixed(0) : '',
    );
    final refC = TextEditingController();
    final notesC = TextEditingController();
    final invoiceRefC = TextEditingController();
    String paymentMode = 'Bank Transfer';
    DateTime paymentDate = DateTime.now();
    String? attachmentUrl;
    String? uploadingName;
    bool isSaving = false;
    String? dialogError;
    ProjectModel? selectedProject;

    // Load projects for optional linking
    ProjectService().fetchProjects().then((projs) {
      if (projs.isNotEmpty) {
        try {
          selectedProject = projs.firstWhere(
            (p) => p.id == party.projectId?.toString(),
            orElse: () => projs.first,
          );
        } catch (_) {}
      }
    });

    final formKey = GlobalKey<FormState>();

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Dialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            width: 480,
            padding: const EdgeInsets.all(24),
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      children: [
                        const Icon(LucideIcons.wallet,
                            color: Color(0xFF059669), size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Record Payment from ${party.name}',
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.x, size: 16),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const Divider(height: 20),

                    // Outstanding Reminder
                    if (party.balance > 0)
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.clockAlert,
                                size: 15, color: Color(0xFFB45309)),
                            const SizedBox(width: 8),
                            Text(
                              'Current Pending Balance: ₹${fmt.format(party.balance.toInt())}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFB45309),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Error banner if any
                    if (dialogError != null)
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(LucideIcons.alertCircle,
                                size: 16, color: Colors.red.shade700),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                dialogError!,
                                style: TextStyle(
                                    fontSize: 12, color: Colors.red.shade800),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Amount Field
                    TextFormField(
                      controller: amountC,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Amount is required';
                        }
                        final val = double.tryParse(v.trim()) ?? 0;
                        if (val <= 0) {
                          return 'Enter a valid amount greater than 0';
                        }
                        return null;
                      },
                      decoration: InputDecoration(
                        labelText: 'Payment Amount (₹) *',
                        prefixIcon:
                            const Icon(LucideIcons.indianRupee, size: 16),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Payment Mode Dropdown
                    CustomOverlayDropdown<String>(
                      label: 'Payment Mode',
                      value: paymentMode,
                      items: const [
                        'Bank Transfer',
                        'UPI',
                        'Cash',
                        'Cheque',
                        'Card'
                      ],
                      itemLabel: (m) => m,
                      prefixIcon: LucideIcons.creditCard,
                      isDark: Theme.of(context).brightness == Brightness.dark,
                      onChanged: (v) => setS(() => paymentMode = v),
                    ),
                    const SizedBox(height: 12),

                    // UTR / Reference ID Field (enforced backend duplicate check)
                    TextFormField(
                      controller: refC,
                      decoration: InputDecoration(
                        labelText: 'Transaction / UTR Reference ID',
                        hintText: 'e.g. UTR42981092',
                        prefixIcon: const Icon(LucideIcons.hash, size: 16),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Invoice Reference
                    TextFormField(
                      controller: invoiceRefC,
                      decoration: InputDecoration(
                        labelText: 'Invoice / Bill Reference (Optional)',
                        hintText: 'e.g. INV-2024-001',
                        prefixIcon: const Icon(LucideIcons.receipt, size: 16),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Payment Date Picker
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: paymentDate,
                          firstDate: DateTime(2020),
                          lastDate:
                              DateTime.now().add(const Duration(days: 30)),
                        );
                        if (picked != null) {
                          setS(() => paymentDate = picked);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey.shade400),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.calendar, size: 16),
                            const SizedBox(width: 10),
                            Text(
                              'Date: ${DateFormat('dd MMM yyyy').format(paymentDate)}',
                              style: const TextStyle(fontSize: 13),
                            ),
                            const Spacer(),
                            const Icon(LucideIcons.chevronDown, size: 14),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Notes Field
                    TextFormField(
                      controller: notesC,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Notes / Remarks',
                        prefixIcon: const Icon(LucideIcons.fileText, size: 16),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Receipt Upload Button
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: () async {
                            final res = await FilePicker.pickFiles(
                              type: FileType.custom,
                              allowedExtensions: [
                                'jpg',
                                'jpeg',
                                'png',
                                'webp',
                                'pdf'
                              ],
                            );
                            if (res.isNotEmpty) {
                              final file = res.first;
                              final bytes = await file.readAsBytes();
                              setS(() => uploadingName = file.name);
                              final url = await ref
                                  .read(paymentKhataProvider.notifier)
                                  .uploadProof(bytes, file.name);
                              setS(() {
                                attachmentUrl = url;
                                uploadingName = null;
                              });
                            }
                          },
                          icon: const Icon(LucideIcons.uploadCloud, size: 15),
                          label: Text(
                            attachmentUrl != null
                                ? 'Proof Attached'
                                : uploadingName != null
                                    ? 'Uploading...'
                                    : 'Attach Receipt / Proof',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        if (attachmentUrl != null) ...[
                          const SizedBox(width: 8),
                          const Icon(LucideIcons.checkCircle2,
                              size: 16, color: Color(0xFF059669)),
                          const SizedBox(width: 4),
                          const Text('Attached',
                              style: TextStyle(
                                  fontSize: 11, color: Color(0xFF059669))),
                        ],
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Submit Button
                    ElevatedButton(
                      onPressed: isSaving
                          ? null
                          : () async {
                              if (!(formKey.currentState?.validate() ??
                                  false)) {
                                return;
                              }
                              setS(() {
                                isSaving = true;
                                dialogError = null;
                              });

                              try {
                                final amount =
                                    double.parse(amountC.text.trim());
                                await ref
                                    .read(paymentKhataProvider.notifier)
                                    .recordPayment(
                                      partyId: party.id,
                                      amount: amount,
                                      paymentMode: paymentMode,
                                      referenceNo: refC.text.trim().isNotEmpty
                                          ? refC.text.trim()
                                          : null,
                                      date: paymentDate,
                                      notes: notesC.text.trim().isNotEmpty
                                          ? notesC.text.trim()
                                          : null,
                                      projectId: selectedProject?.id != null
                                          ? int.tryParse(selectedProject!.id)
                                          : party.projectId,
                                      invoiceReference:
                                          invoiceRefC.text.trim().isNotEmpty
                                              ? invoiceRefC.text.trim()
                                              : null,
                                      attachmentUrl: attachmentUrl,
                                    );

                                if (ctx.mounted) {
                                  Navigator.pop(ctx);
                                }
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                          'Payment successfully recorded and synced to ledger!'),
                                      backgroundColor: Color(0xFF059669),
                                    ),
                                  );
                                }
                              } catch (e) {
                                setS(() {
                                  isSaving = false;
                                  dialogError = e
                                      .toString()
                                      .replaceAll('Exception:', '')
                                      .trim();
                                });
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(46),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      child: isSaving
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2),
                            )
                          : const Text('Confirm & Save Payment',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── Add Bill / Invoice Dialog ───────────────────────────────────────────
  void _showAddInvoiceDialog(BuildContext context, Party party) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final amountC = TextEditingController();
    final invoiceRefC = TextEditingController();
    final descC = TextEditingController();
    DateTime invoiceDate = DateTime.now();
    bool isSaving = false;
    String? dialogError;
    final formKey = GlobalKey<FormState>();

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Dialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            width: 440,
            padding: const EdgeInsets.all(24),
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.filePlus,
                          color: AppColors.primary, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Add Invoice / Bill for ${party.name}',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.x, size: 16),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  if (dialogError != null)
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(dialogError!,
                          style: TextStyle(
                              color: Colors.red.shade800, fontSize: 12)),
                    ),
                  TextFormField(
                    controller: amountC,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'Amount is required';
                      }
                      final val = double.tryParse(v.trim()) ?? 0;
                      if (val <= 0) {
                        return 'Enter a valid amount';
                      }
                      return null;
                    },
                    decoration: InputDecoration(
                      labelText: 'Invoice Amount (₹) *',
                      prefixIcon: const Icon(LucideIcons.indianRupee, size: 16),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: invoiceRefC,
                    decoration: InputDecoration(
                      labelText: 'Invoice Number (e.g. INV-2024-001)',
                      prefixIcon: const Icon(LucideIcons.receipt, size: 16),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: descC,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Description / Scope of Work',
                      prefixIcon: const Icon(LucideIcons.fileText, size: 16),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: isSaving
                        ? null
                        : () async {
                            if (!(formKey.currentState?.validate() ?? false)) {
                              return;
                            }
                            setS(() {
                              isSaving = true;
                              dialogError = null;
                            });

                            try {
                              final amount = double.parse(amountC.text.trim());
                              await ref
                                  .read(paymentKhataProvider.notifier)
                                  .recordInvoice(
                                    partyId: party.id,
                                    amount: amount,
                                    date: invoiceDate,
                                    description: descC.text.trim().isNotEmpty
                                        ? descC.text.trim()
                                        : null,
                                    invoiceReference:
                                        invoiceRefC.text.trim().isNotEmpty
                                            ? invoiceRefC.text.trim()
                                            : null,
                                  );

                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                              }
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content:
                                        Text('Invoice added to client Khata!'),
                                    backgroundColor: AppColors.primary,
                                  ),
                                );
                              }
                            } catch (e) {
                              setS(() {
                                isSaving = false;
                                dialogError = e
                                    .toString()
                                    .replaceAll('Exception:', '')
                                    .trim();
                              });
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isDark
                          ? const Color(0xFF0F172A)
                          : const Color(0xFFF1F5F9),
                      foregroundColor:
                          isDark ? AppColors.primaryLight : AppColors.primary,
                      side: BorderSide(
                        color: isDark
                            ? const Color(0xFF334155)
                            : const Color(0xFFE2E8F0),
                      ),
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999)),
                      elevation: 0,
                    ),
                    child: isSaving
                        ? SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                                color: isDark
                                    ? AppColors.primaryLight
                                    : AppColors.primary,
                                strokeWidth: 2),
                          )
                        : Text('Add Invoice & Update Balance',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? AppColors.primaryLight
                                  : AppColors.primary,
                            )),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── Add Client / Party Dialog ───────────────────────────────────────────
  void _showAddClientDialog(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final nameC = TextEditingController();
    final companyC = TextEditingController();
    final phoneC = TextEditingController();
    final emailC = TextEditingController();
    bool isSaving = false;
    String? dialogError;
    final formKey = GlobalKey<FormState>();

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Dialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            width: 440,
            padding: const EdgeInsets.all(24),
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.userPlus,
                          color: AppColors.primary, size: 20),
                      const SizedBox(width: 10),
                      const Text(
                        'Add Client to Khata',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(LucideIcons.x, size: 16),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  if (dialogError != null)
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(dialogError!,
                          style: TextStyle(
                              color: Colors.red.shade800, fontSize: 12)),
                    ),
                  TextFormField(
                    controller: nameC,
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'Client name is required';
                      }
                      return null;
                    },
                    decoration: InputDecoration(
                      labelText: 'Client Name *',
                      prefixIcon: const Icon(LucideIcons.user, size: 16),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: companyC,
                    decoration: InputDecoration(
                      labelText: 'Company / Organization Name',
                      prefixIcon: const Icon(LucideIcons.building, size: 16),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: phoneC,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Contact Phone Number',
                      prefixIcon: const Icon(LucideIcons.phone, size: 16),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: emailC,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: 'Email Address',
                      prefixIcon: const Icon(LucideIcons.mail, size: 16),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: isSaving
                        ? null
                        : () async {
                            if (!(formKey.currentState?.validate() ?? false)) {
                              return;
                            }
                            setS(() {
                              isSaving = true;
                              dialogError = null;
                            });

                            try {
                              await ref
                                  .read(paymentKhataProvider.notifier)
                                  .createClientParty(
                                    name: nameC.text.trim(),
                                    companyName: companyC.text.trim().isNotEmpty
                                        ? companyC.text.trim()
                                        : null,
                                    phone: phoneC.text.trim().isNotEmpty
                                        ? phoneC.text.trim()
                                        : null,
                                    email: emailC.text.trim().isNotEmpty
                                        ? emailC.text.trim()
                                        : null,
                                  );

                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                              }
                            } catch (e) {
                              setS(() {
                                isSaving = false;
                                dialogError = e
                                    .toString()
                                    .replaceAll('Exception:', '')
                                    .trim();
                              });
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isDark
                          ? const Color(0xFF0F172A)
                          : const Color(0xFFF1F5F9),
                      foregroundColor:
                          isDark ? AppColors.primaryLight : AppColors.primary,
                      side: BorderSide(
                        color: isDark
                            ? const Color(0xFF334155)
                            : const Color(0xFFE2E8F0),
                      ),
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999)),
                      elevation: 0,
                    ),
                    child: isSaving
                        ? SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                                color: isDark
                                    ? AppColors.primaryLight
                                    : AppColors.primary,
                                strokeWidth: 2),
                          )
                        : Text('Save Client',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? AppColors.primaryLight
                                  : AppColors.primary,
                            )),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── Receipt Proof Preview Dialog ─────────────────────────────────────────
  void _showReceiptPreviewDialog(BuildContext context, String url) {
    final fullUrl = url.startsWith('http') ? url : '${ApiConfig.baseUrl}$url';

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Container(
          width: 500,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(LucideIcons.fileCheck,
                      color: AppColors.primary, size: 18),
                  const SizedBox(width: 8),
                  const Text('Payment Proof Attachment',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 16),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  fullUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Container(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        const Icon(LucideIcons.fileText,
                            size: 48, color: Colors.grey),
                        const SizedBox(height: 8),
                        Text('Attachment: $url',
                            style: const TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Empty & Loading States ──────────────────────────────────────────────
  Widget _buildLoadingState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(strokeWidth: 2.5),
          const SizedBox(height: 16),
          Text(
            'Loading Khata Ledgers & Payment Data...',
            style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () =>
                ref.read(paymentKhataProvider.notifier).loadInitialData(),
            icon: const Icon(LucideIcons.refreshCw, size: 14),
            label: const Text('Refresh / Retry'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(String error, bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(LucideIcons.alertTriangle, size: 48, color: Colors.amber),
          const SizedBox(height: 12),
          Text(
            'Unable to connect to financial server',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            error,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () =>
                ref.read(paymentKhataProvider.notifier).loadInitialData(),
            icon: const Icon(LucideIcons.refreshCw, size: 14),
            label: const Text('Retry Connection'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyClients(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(LucideIcons.users, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          const Text(
            'No clients found matching filter',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            'Sync clients from projects or add a new client to get started.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () =>
                ref.read(paymentKhataProvider.notifier).syncFromProjects(),
            icon: const Icon(LucideIcons.refreshCw, size: 14),
            label: const Text('Sync Projects Now'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptySelection(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(LucideIcons.receipt, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          const Text(
            'Select a client from the list',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'View running financial ledger statements and record payments.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyTransactions(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(LucideIcons.bookOpen, size: 40, color: Colors.grey.shade400),
          const SizedBox(height: 10),
          const Text(
            'No transactions recorded yet',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Use "Add Bill" or "Record Payment" to post ledger entries.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }
}
