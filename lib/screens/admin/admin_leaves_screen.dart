import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/leave_request_model.dart';
import '../../providers/employees_provider.dart';
import '../../providers/leave_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/document_storage_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common/apex_action_menu.dart';
import '../../widgets/premium/toast_service.dart';

class AdminLeavesScreen extends ConsumerStatefulWidget {
  final String? targetId;

  const AdminLeavesScreen({super.key, this.targetId});

  @override
  ConsumerState<AdminLeavesScreen> createState() => _AdminLeavesScreenState();
}

class _AdminLeavesScreenState extends ConsumerState<AdminLeavesScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  AnimationController? _refreshAnimController;

  AnimationController get _animController {
    return _refreshAnimController ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
  }

  String _selectedStatus = 'All';
  String _selectedType = 'All';
  String? _processedTargetId;

  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  bool _isAllMonths = false;
  bool _isRefreshing = false;

  final List<String> _statusFilters = ['All', 'Pending', 'Approved', 'Rejected', 'Expired'];

  static const List<String> _defaultLeaveTypes = [
    'Casual Leave',
    'Sick Leave',
    'Earned Leave',
    'Emergency Leave',
    'Unpaid Leave',
  ];

  void _goToPreviousMonth() {
    setState(() {
      _isAllMonths = false;
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1);
    });
  }

  void _goToNextMonth() {
    setState(() {
      _isAllMonths = false;
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
    });
  }

  void _toggleAllMonths() {
    setState(() {
      _isAllMonths = !_isAllMonths;
    });
  }

  bool _isLeaveInSelectedMonth(LeaveRequestModel item) {
    if (_isAllMonths) return true;
    final monthStart = DateTime(_selectedMonth.year, _selectedMonth.month, 1);
    final monthEnd = DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0, 23, 59, 59);
    return (item.fromDate.isBefore(monthEnd.add(const Duration(seconds: 1))) &&
            item.toDate.isAfter(monthStart.subtract(const Duration(seconds: 1)))) ||
           (item.appliedOn.year == _selectedMonth.year && item.appliedOn.month == _selectedMonth.month);
  }

  Future<void> _handleRefresh() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    _animController.repeat();
    try {
      await ref.read(adminLeavesProvider.notifier).refresh();
    } finally {
      if (mounted) {
        _animController.stop();
        _animController.reset();
        setState(() => _isRefreshing = false);
      }
    }
  }

  Future<void> _quickApprove(LeaveRequestModel leave) async {
    final success = await ref
        .read(adminLeavesProvider.notifier)
        .approveLeave(leave.id);
    if (mounted) {
      if (success) {
        ToastService.success(
          context,
          "Leave for ${leave.employeeName} approved.",
          title: 'Approved',
          source: 'Leaves',
        );
      } else {
        ToastService.error(
          context,
          "Failed to approve leave request.",
          title: 'Approval Failed',
          source: 'Leaves',
        );
      }
    }
  }

  List<LeaveRequestModel> _filterLeaves(List<LeaveRequestModel> list) {
    return list.where((item) {
      if (_selectedStatus != 'All') {
        if (_selectedStatus == 'Expired') {
          if (!item.isExpired) return false;
        } else if (_selectedStatus == 'Pending') {
          if (item.status.toLowerCase() != 'pending' || item.isExpired) return false;
        } else {
          if (item.status.toLowerCase() != _selectedStatus.toLowerCase()) return false;
        }
      }
      if (_selectedType != 'All') {
        if (item.leaveType.toLowerCase() != _selectedType.toLowerCase()) return false;
      }
      final search = _searchController.text.trim();
      if (search.isNotEmpty) {
        final q = search.toLowerCase();
        final matchName = item.employeeName.toLowerCase().contains(q);
        final matchReason = item.reason.toLowerCase().contains(q);
        final matchType = item.leaveType.toLowerCase().contains(q);
        if (!matchName && !matchReason && !matchType) return false;
      }
      return true;
    }).toList();
  }

  Widget _buildMonthSelectorPill(bool isDark) {
    final monthText = _isAllMonths
        ? 'All Months'
        : DateFormat('MMMM yyyy').format(_selectedMonth);

    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(LucideIcons.chevronLeft, size: 16),
            onPressed: _goToPreviousMonth,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            splashRadius: 16,
            color: isDark ? Colors.white70 : const Color(0xFF475569),
            tooltip: 'Previous Month',
          ),
          Tooltip(
            message: _isAllMonths ? 'Click to select current month' : 'Click to view all months',
            child: InkWell(
              onTap: _toggleAllMonths,
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: SizedBox(
                  width: 135,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _isAllMonths ? LucideIcons.calendarRange : LucideIcons.calendarDays,
                        size: 14,
                        color: const Color(0xFF6366F1),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          monthText,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(LucideIcons.chevronRight, size: 16),
            onPressed: _goToNextMonth,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            splashRadius: 16,
            color: isDark ? Colors.white70 : const Color(0xFF475569),
            tooltip: 'Next Month',
          ),
        ],
      ),
    );
  }

  Widget _buildCircularRefreshButton(bool isDark) {
    return Tooltip(
      message: 'Refresh Leave Requests',
      child: InkWell(
        onTap: _handleRefresh,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
            ),
          ),
          alignment: Alignment.center,
          child: RotationTransition(
            turns: _animController,
            child: Icon(
              LucideIcons.refreshCw,
              size: 16,
              color: isDark ? Colors.white70 : const Color(0xFF475569),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExportCsvButton(List<LeaveRequestModel> leaves, bool isDark) {
    return Tooltip(
      message: 'Export Filtered Leaves (CSV)',
      child: InkWell(
        onTap: () => _exportCsv(leaves),
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
            ),
          ),
          alignment: Alignment.center,
          child: Icon(
            LucideIcons.download,
            size: 16,
            color: isDark ? Colors.white70 : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  Future<void> _exportCsv(List<LeaveRequestModel> leaves) async {
    if (leaves.isEmpty) {
      ToastService.warning(
        context,
        'No leave records to export.',
        title: 'Nothing to Export',
        source: 'Leaves',
      );
      return;
    }

    try {
      final rows = <List<dynamic>>[
        [
          'Employee ID',
          'Employee Name',
          'Leave Type',
          'From Date',
          'To Date',
          'Total Days',
          'Status',
          'Applied On',
          'Reason',
          'Rejection Reason'
        ],
        ...leaves.map((l) => [
          l.employeeId,
          l.employeeName,
          l.leaveType,
          DateFormat('yyyy-MM-dd').format(l.fromDate),
          DateFormat('yyyy-MM-dd').format(l.toDate),
          l.totalDays,
          l.status,
          DateFormat('yyyy-MM-dd HH:mm').format(l.appliedOn),
          l.reason,
          l.rejectionReason ?? '',
        ]),
      ];

      final csvString =
          '\uFEFF${rows.map((r) => r.map((c) => '"${c.toString().replaceAll('"', '""')}"').join(',')).join('\r\n')}';
      final csvBytes = utf8.encode(csvString);
      final monthLabel = _isAllMonths
          ? 'All_Time'
          : DateFormat('MMMM_yyyy').format(_selectedMonth);
      final fileName = 'Leaves_Report_$monthLabel.csv';
      final savedPath = await DocumentStorageService.instance.saveApexDeskReport(fileName, csvBytes);

      if (mounted) {
        ToastService.success(
          context,
          'Leaves CSV report saved: $fileName',
          title: 'Exported',
          source: 'Leaves',
          actionLabel: 'Open',
          onAction: () => DocumentStorageService.instance.openFileInExplorer(savedPath),
        );
      }
    } catch (e) {
      if (mounted) {
        ToastService.error(
          context,
          'CSV export failed: $e',
          title: 'Export Failed',
          source: 'Leaves',
        );
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _refreshAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _checkTargetId();
  }

  @override
  void didUpdateWidget(covariant AdminLeavesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkTargetId();
  }

  void _checkTargetId() {
    final targetId = widget.targetId;
    if (targetId != null && targetId.isNotEmpty && targetId != _processedTargetId) {
      _processedTargetId = targetId;
      _selectedStatus = 'All';
      _selectedType = 'All';
      _searchController.clear();

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final leavesAsync = ref.read(adminLeavesProvider);
        leavesAsync.whenData((leaves) {
          final target = leaves.firstWhere(
            (l) => l.id.toString() == targetId || l.employeeId.toLowerCase() == targetId.toLowerCase(),
            orElse: () => LeaveRequestModel(
              id: -1,
              employeeId: '',
              employeeName: '',
              leaveType: '',
              fromDate: DateTime.now(),
              toDate: DateTime.now(),
              totalDays: 0,
              reason: '',
              status: '',
              appliedOn: DateTime.now(),
            ),
          );
          if (target.id == -1) {
            ToastService.error(
              context,
              'Related leave request is no longer available.',
              title: 'Not Found',
              source: 'Leaves',
            );
          } else {
            _showLeaveDetailsDialog(target, Theme.of(context).brightness == Brightness.dark);
          }
        });
      });
    }
  }

  @override
  void dispose() {
    _refreshAnimController?.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final leavesAsync = ref.watch(adminLeavesProvider);
    final leaveTypesAsync = ref.watch(employeeLeaveTypesProvider);

    // Compute dynamic leave types
    final availableConfiguredTypes = leaveTypesAsync.asData?.value ?? _defaultLeaveTypes;
    final dynamicTypesSet = <String>{'All', ...availableConfiguredTypes};
    leavesAsync.whenData((leaves) {
      for (final l in leaves) {
        if (l.leaveType.trim().isNotEmpty) {
          dynamicTypesSet.add(l.leaveType.trim());
        }
      }
    });
    final typeFilters = dynamicTypesSet.toList();
    if (!typeFilters.contains(_selectedType)) {
      _selectedType = 'All';
    }

    final allLeaves = leavesAsync.asData?.value ?? [];
    final monthLeaves = allLeaves.where(_isLeaveInSelectedMonth).toList();
    final filtered = _filterLeaves(monthLeaves);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(28.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Page Header with Month Selector, Export CSV & Circular Refresh
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Leave Requests',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Review and manage employee leave applications',
                        style: TextStyle(
                          fontSize: 14,
                          color: isDark ? Colors.white60 : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _buildMonthSelectorPill(isDark),
                      OutlinedButton.icon(
                        onPressed: () => _showLeaveAdjustmentDialog(context, isDark),
                        icon: const Icon(LucideIcons.slidersHorizontal, size: 15),
                        label: const Text('Adjust Leaves (+/-)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: BorderSide(color: AppColors.primary.withValues(alpha: 0.45)),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      _buildExportCsvButton(filtered, isDark),
                      _buildCircularRefreshButton(isDark),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // 2. Summary Statistics Cards
              leavesAsync.maybeWhen(
                data: (_) {
                  final total = monthLeaves.length;
                  final pending = monthLeaves.where((l) => l.status.toLowerCase() == 'pending' && !l.isExpired).length;
                  final approved = monthLeaves.where((l) => l.status.toLowerCase() == 'approved').length;
                  final rejected = monthLeaves.where((l) => l.status.toLowerCase() == 'rejected').length;

                  return _buildSummaryCards(
                    isDark,
                    total: total,
                    pending: pending,
                    approved: approved,
                    rejected: rejected,
                  );
                },
                orElse: () => _buildSummaryCards(
                  isDark,
                  total: 0,
                  pending: 0,
                  approved: 0,
                  rejected: 0,
                ),
              ),
              const SizedBox(height: 16),
              _buildPolicyTogglesBar(isDark),

              const SizedBox(height: 24),

              // 3. Search & Filter Bar
              _buildFilterBar(isDark, typeFilters),

              const SizedBox(height: 20),

              // 4. Leave Requests Table / List
              leavesAsync.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: CircularProgressIndicator(color: Color(0xFF6366F1)),
                  ),
                ),
                error: (err, stack) => Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(LucideIcons.alertTriangle, color: Colors.amber, size: 40),
                      const SizedBox(height: 12),
                      Text(
                        "Failed to load leave requests: $err",
                        style: const TextStyle(color: Colors.redAccent),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _handleRefresh,
                        child: const Text("Retry"),
                      ),
                    ],
                  ),
                ),
                data: (_) {
                  if (filtered.isEmpty) {
                    return _buildEmptyState(isDark);
                  }

                  return _buildLeaveTable(filtered, isDark);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryCards(
    bool isDark, {
    required int total,
    required int pending,
    required int approved,
    required int rejected,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double cardWidth;
        if (constraints.maxWidth < 600) {
          cardWidth = constraints.maxWidth;
        } else if (constraints.maxWidth < 960) {
          cardWidth = (constraints.maxWidth - 12) / 2;
        } else {
          cardWidth = (constraints.maxWidth - 36) / 4;
        }

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _KpiCard(
              width: cardWidth,
              isDark: isDark,
              title: 'Total Requests',
              value: '$total',
              icon: LucideIcons.fileSpreadsheet,
              accentColor: const Color(0xFF3B82F6),
              isActive: _selectedStatus == 'All',
              onTap: () {
                setState(() => _selectedStatus = 'All');
              },
            ),
            _KpiCard(
              width: cardWidth,
              isDark: isDark,
              title: 'Pending',
              value: '$pending',
              icon: LucideIcons.clock,
              accentColor: const Color(0xFFF59E0B),
              isActive: _selectedStatus == 'Pending',
              isHighlighted: pending > 0,
              onTap: () {
                setState(() => _selectedStatus = 'Pending');
              },
            ),
            _KpiCard(
              width: cardWidth,
              isDark: isDark,
              title: 'Approved',
              value: '$approved',
              icon: LucideIcons.checkCircle2,
              accentColor: const Color(0xFF10B981),
              isActive: _selectedStatus == 'Approved',
              onTap: () {
                setState(() => _selectedStatus = 'Approved');
              },
            ),
            _KpiCard(
              width: cardWidth,
              isDark: isDark,
              title: 'Rejected',
              value: '$rejected',
              icon: LucideIcons.xCircle,
              accentColor: const Color(0xFFEF4444),
              isActive: _selectedStatus == 'Rejected',
              onTap: () {
                setState(() => _selectedStatus = 'Rejected');
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildFilterBar(bool isDark, List<String> typeFilters) {
    return Row(
      children: [
        // Search input expanding up to the 'All' dropdown
        Expanded(
          child: SizedBox(
            height: 40,
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                fontSize: 13.5,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
              decoration: InputDecoration(
                hintText: "Search employee or reason...",
                hintStyle: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                ),
                prefixIcon: const Icon(LucideIcons.search, size: 16),
                filled: true,
                fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(
                    color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(
                    color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: const BorderSide(color: Color(0xFF6366F1), width: 1.5),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),

        // Leave Type Filter Dropdown
        Container(
          height: 40,
          constraints: const BoxConstraints(minWidth: 180),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: PopupMenuButton<String>(
              tooltip: '',
              position: PopupMenuPosition.under,
              offset: const Offset(0, 6),
              elevation: 0,
              shadowColor: Colors.transparent,
              constraints: const BoxConstraints(minWidth: 180),
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: apexPopupMenuShape(isDark),
              onSelected: (val) {
                setState(() => _selectedType = val);
              },
              itemBuilder: (context) {
                return typeFilters.map((t) {
                  final isSelected = t == _selectedType;
                  return PopupMenuItem<String>(
                    value: t,
                    height: 38,
                    child: _HoverPopupItem(
                      label: t,
                      isSelected: isSelected,
                      isDark: isDark,
                    ),
                  );
                }).toList();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _selectedType,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      LucideIcons.chevronDown,
                      size: 14,
                      color: isDark ? Colors.white60 : const Color(0xFF64748B),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Status Filter Dropdown
        Container(
          height: 40,
          constraints: const BoxConstraints(minWidth: 160),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: PopupMenuButton<String>(
              tooltip: '',
              position: PopupMenuPosition.under,
              offset: const Offset(0, 6),
              elevation: 0,
              shadowColor: Colors.transparent,
              constraints: const BoxConstraints(minWidth: 160),
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: apexPopupMenuShape(isDark),
              onSelected: (val) {
                setState(() => _selectedStatus = val);
              },
              itemBuilder: (context) {
                return _statusFilters.map((s) {
                  final isSelected = s == _selectedStatus;
                  return PopupMenuItem<String>(
                    value: s,
                    height: 38,
                    child: _HoverPopupItem(
                      label: 'Status: $s',
                      isSelected: isSelected,
                      isDark: isDark,
                    ),
                  );
                }).toList();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Status: $_selectedStatus",
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      LucideIcons.chevronDown,
                      size: 14,
                      color: isDark ? Colors.white60 : const Color(0xFF64748B),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLeaveTable(List<LeaveRequestModel> leaves, bool isDark) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final dataTable = DataTable(
              showCheckboxColumn: false,
              headingRowColor: WidgetStateProperty.all(
                isDark
                    ? const Color(0xFF0F172A).withValues(alpha: 0.6)
                    : const Color(0xFFF8FAFC),
              ),
              headingTextStyle: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: isDark ? Colors.white70 : const Color(0xFF475569),
              ),
              dataRowMaxHeight: 64,
              horizontalMargin: 20,
              columnSpacing: 24,
              columns: const [
                DataColumn(label: Text('Employee')),
                DataColumn(label: Text('Leave Type')),
                DataColumn(label: Text('From')),
                DataColumn(label: Text('To')),
                DataColumn(label: Text('Total Days')),
                DataColumn(label: Text('Reason')),
                DataColumn(label: Text('Applied On')),
                DataColumn(label: Text('Status')),
                DataColumn(label: Text('Action')),
              ],
              rows: leaves.map((leave) {
                final fromStr = DateFormat('dd MMM yyyy').format(leave.fromDate);
                final toStr = DateFormat('dd MMM yyyy').format(leave.toDate);
                final appliedStr = DateFormat('dd MMM').format(leave.appliedOn);
                final isPending = leave.status.toLowerCase() == 'pending';

                return DataRow(
                  onSelectChanged: (_) => _showLeaveDetailsDialog(leave, isDark),
                  cells: [
                    // Employee Info
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: const Color(0xFF6366F1).withValues(alpha: 0.15),
                            child: Text(
                              leave.employeeName.isNotEmpty
                                  ? leave.employeeName[0].toUpperCase()
                                  : 'E',
                              style: const TextStyle(
                                color: Color(0xFF6366F1),
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                leave.employeeName,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                ),
                              ),
                              Text(
                                leave.employeeId,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Leave Type
                    DataCell(
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          leave.leaveType,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: isDark ? Colors.white70 : const Color(0xFF334155),
                          ),
                        ),
                      ),
                    ),
                    // From
                    DataCell(Text(fromStr, style: const TextStyle(fontSize: 13))),
                    // To
                    DataCell(Text(toStr, style: const TextStyle(fontSize: 13))),
                    // Total Days
                    DataCell(
                      Text(
                        "${leave.totalDays} ${leave.totalDays > 1 ? 'Days' : 'Day'}",
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ),
                    // Reason
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 180),
                        child: Tooltip(
                          message: leave.reason,
                          waitDuration: const Duration(milliseconds: 300),
                          child: Text(
                            leave.reason,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: isDark ? Colors.white60 : const Color(0xFF64748B),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Applied On
                    DataCell(Text(appliedStr, style: const TextStyle(fontSize: 12.5))),
                    // Status Badge
                    DataCell(_buildStatusBadge(leave.displayStatus)),
                    // Action View & Quick Actions
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isPending && !leave.isExpired) ...[
                            Tooltip(
                              message: 'Quick Approve',
                              child: InkWell(
                                onTap: () => _quickApprove(leave),
                                borderRadius: BorderRadius.circular(6),
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: const Color(0xFF10B981).withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: const Icon(
                                    LucideIcons.check,
                                    size: 14,
                                    color: Color(0xFF10B981),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Tooltip(
                              message: 'Reject Leave',
                              child: InkWell(
                                onTap: () => _showRejectDialog(leave, isDark),
                                borderRadius: BorderRadius.circular(6),
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: const Icon(
                                    LucideIcons.x,
                                    size: 14,
                                    color: Color(0xFFEF4444),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          OutlinedButton(
                            onPressed: () => _showLeaveDetailsDialog(leave, isDark),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              side: BorderSide(
                                color: const Color(0xFF6366F1).withValues(alpha: 0.5),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: const Text(
                              "View",
                              style: TextStyle(
                                color: Color(0xFF6366F1),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }).toList(),
            );

            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: constraints.maxWidth),
                child: dataTable,
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    final lower = status.toLowerCase();
    Color bgColor;
    Color textColor;
    IconData icon;

    if (lower == 'approved') {
      bgColor = const Color(0xFF10B981).withValues(alpha: 0.12);
      textColor = const Color(0xFF10B981);
      icon = LucideIcons.check;
    } else if (lower == 'rejected') {
      bgColor = const Color(0xFFEF4444).withValues(alpha: 0.12);
      textColor = const Color(0xFFEF4444);
      icon = LucideIcons.x;
    } else if (lower == 'expired' || lower == 'lapsed') {
      bgColor = const Color(0xFFEF4444).withValues(alpha: 0.12);
      textColor = const Color(0xFFEF4444);
      icon = LucideIcons.calendarX;
    } else {
      bgColor = const Color(0xFFF59E0B).withValues(alpha: 0.12);
      textColor = const Color(0xFFF59E0B);
      icon = LucideIcons.clock;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: textColor),
          const SizedBox(width: 5),
          Text(
            status,
            style: TextStyle(
              color: textColor,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF6366F1).withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              LucideIcons.calendarX,
              color: Color(0xFF6366F1),
              size: 44,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            "No Leave Requests Found",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "There are currently no leave applications matching your filter criteria.",
            style: TextStyle(
              fontSize: 13.5,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  void _showLeaveDetailsDialog(LeaveRequestModel leave, bool isDark) {
    final fromStr = DateFormat('dd MMM yyyy').format(leave.fromDate);
    final toStr = DateFormat('dd MMM yyyy').format(leave.toDate);
    final appliedStr = DateFormat('dd MMM yyyy, hh:mm a').format(leave.appliedOn);

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final isPending = leave.status.toLowerCase() == 'pending';
            final isExpired = leave.isExpired;
            final canTakeAction = isPending && !isExpired;

            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
              contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          LucideIcons.calendarDays,
                          color: Color(0xFF6366F1),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        "Leave Application Details",
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  _buildStatusBadge(leave.displayStatus),
                ],
              ),
              content: SizedBox(
                width: 500,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Divider(height: 1),
                    const SizedBox(height: 16),

                    if (isExpired) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(0xFFEF4444).withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: Icon(
                                LucideIcons.alertTriangle,
                                size: 16,
                                color: Color(0xFFEF4444),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    "Leave Request Expired",
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFEF4444),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    "This leave period ($fromStr to $toStr) has already passed without admin action. Approve and Reject actions are disabled.",
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.75)
                                          : const Color(0xFF475569),
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Employee row
                    _detailRow("Employee Name", leave.employeeName, isDark),
                    _detailRow("Employee ID", leave.employeeId, isDark),
                    _detailRow("Leave Type", leave.leaveType, isDark),
                    _detailRow("Leave Duration", "$fromStr to $toStr (${leave.totalDays} ${leave.totalDays > 1 ? 'Days' : 'Day'})", isDark),
                    _detailRow("Applied On", appliedStr, isDark),

                    const SizedBox(height: 12),
                    Text(
                      "Reason for Leave:",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Text(
                        leave.reason,
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.white : const Color(0xFF1E293B),
                        ),
                      ),
                    ),

                    if (leave.reviewedBy != null) ...[
                      const SizedBox(height: 16),
                      _detailRow("Reviewed By", leave.reviewedBy ?? 'Admin', isDark),
                      if (leave.reviewedAt != null)
                        _detailRow("Reviewed At", DateFormat('dd MMM yyyy, hh:mm a').format(leave.reviewedAt!), isDark),
                    ],

                    if (leave.rejectionReason != null && leave.rejectionReason!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        "Rejection Reason:",
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFEF4444),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          leave.rejectionReason!,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFFEF4444),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text("Close"),
                ),
                if (canTakeAction) ...[
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _showRejectDialog(leave, isDark);
                    },
                    icon: const Icon(LucideIcons.x, size: 16),
                    label: const Text("Reject"),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFEF4444),
                      side: const BorderSide(color: Color(0xFFEF4444)),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      final success = await ref
                          .read(adminLeavesProvider.notifier)
                          .approveLeave(leave.id);
                      if (mounted) {
                        if (success) {
                          ToastService.success(
                            this.context,
                            "Leave request approved.",
                            title: 'Approved',
                            source: 'Leaves',
                          );
                        } else {
                          ToastService.error(
                            this.context,
                            "Failed to approve leave request.",
                            title: 'Approval Failed',
                            source: 'Leaves',
                          );
                        }
                      }
                    },
                    icon: const Icon(LucideIcons.check, size: 16),
                    label: const Text("Approve"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }

  void _showRejectDialog(LeaveRequestModel leave, bool isDark) {
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(LucideIcons.alertTriangle, color: Color(0xFFEF4444), size: 20),
              ),
              const SizedBox(width: 12),
              const Text("Reject Leave Application", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Are you sure you want to reject ${leave.employeeName}'s leave application for ${leave.totalDays} day(s)?",
                  style: TextStyle(
                    fontSize: 13.5,
                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  "Rejection Reason (Optional):",
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: reasonController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: "e.g. Critical project deadline, please reschedule...",
                    hintStyle: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                    ),
                    filled: true,
                    fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                final reason = reasonController.text.trim();
                final success = await ref
                    .read(adminLeavesProvider.notifier)
                    .rejectLeave(leave.id, reason.isNotEmpty ? reason : null);
                if (mounted) {
                  if (success) {
                    ToastService.warning(
                      context,
                      "Leave request rejected.",
                      title: 'Rejected',
                      source: 'Leaves',
                    );
                  } else {
                    ToastService.error(
                      context,
                      "Failed to reject leave request.",
                      title: 'Rejection Failed',
                      source: 'Leaves',
                    );
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
              ),
              child: const Text("Confirm Rejection"),
            ),
          ],
        );
      },
    );
  }

  Widget _detailRow(String label, String value, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white60 : const Color(0xFF64748B),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPolicyTogglesBar(bool isDark) {
    final settings = ref.watch(companySettingsProvider);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
      ),
      child: Wrap(
        spacing: 24,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.calendarRange, size: 16, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                'Carry Forward (Jan–Dec, resets Jan 1)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(width: 6),
              Switch.adaptive(
                value: settings.carryForwardLeaves,
                onChanged: (val) async {
                  await ref.read(companySettingsProvider.notifier).updateSettings(
                        settings.copyWith(carryForwardLeaves: val),
                      );
                  ref.invalidate(employeeLeaveBalanceProvider);
                },
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.shieldAlert, size: 16, color: Color(0xFFF59E0B)),
              const SizedBox(width: 8),
              Text(
                'Sandwich Leave Rule (Weekends/Holidays between leaves)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(width: 6),
              Switch.adaptive(
                value: settings.sandwichLeaveEnabled,
                onChanged: (val) async {
                  await ref.read(companySettingsProvider.notifier).updateSettings(
                        settings.copyWith(sandwichLeaveEnabled: val),
                      );
                  ref.invalidate(employeeLeaveBalanceProvider);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showLeaveAdjustmentDialog(BuildContext context, bool isDark) async {
    final employees = ref.read(employeesProvider).where((e) => e.employeeId.isNotEmpty).toList();
    if (employees.isEmpty) {
      ToastService.warning(context, 'No employees available to adjust.', title: 'No Employees', source: 'Leaves');
      return;
    }

    String selectedEmpId = employees.first.employeeId;
    bool isAdd = true;
    final daysCtrl = TextEditingController(text: '1');
    final reasonCtrl = TextEditingController();
    bool isSaving = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final period = (year: _selectedMonth.year, month: _selectedMonth.month);
          return Consumer(
            builder: (ctx, dialogRef, _) {
              final adjustmentsAsync = dialogRef.watch(adminLeaveAdjustmentsProvider(period));
              return AlertDialog(
                backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                title: Row(
                  children: [
                    const Icon(LucideIcons.slidersHorizontal, size: 18, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Adjust Employee Leaves (${DateFormat('MMM yyyy').format(_selectedMonth)})',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                content: SizedBox(
                  width: 480,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: selectedEmpId,
                          decoration: const InputDecoration(
                            labelText: 'Employee',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: employees
                              .map((e) => DropdownMenuItem(
                                    value: e.employeeId,
                                    child: Text('${e.name} (${e.employeeId})'),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setDialogState(() => selectedEmpId = v);
                          },
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: SegmentedButton<bool>(
                                segments: const [
                                  ButtonSegment(value: true, label: Text('Add (+)'), icon: Icon(LucideIcons.plus, size: 14)),
                                  ButtonSegment(value: false, label: Text('Remove (-)'), icon: Icon(LucideIcons.minus, size: 14)),
                                ],
                                selected: {isAdd},
                                onSelectionChanged: (s) => setDialogState(() => isAdd = s.first),
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 110,
                              child: TextField(
                                controller: daysCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: const InputDecoration(
                                  labelText: 'Days',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: reasonCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Reason (shown to employee)',
                            hintText: 'e.g. Weekend comp-off / Manual deduction',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: isSaving
                                ? null
                                : () async {
                                    final parsedDays = double.tryParse(daysCtrl.text.trim());
                                    if (parsedDays == null || parsedDays <= 0) {
                                      ToastService.warning(context, 'Enter valid days > 0', title: 'Invalid Days', source: 'Leaves');
                                      return;
                                    }
                                    if (reasonCtrl.text.trim().isEmpty) {
                                      ToastService.warning(context, 'Please enter a reason', title: 'Reason Required', source: 'Leaves');
                                      return;
                                    }
                                    setDialogState(() => isSaving = true);
                                    try {
                                      await ref.read(leaveServiceProvider).createAdminLeaveAdjustment(
                                            employeeId: selectedEmpId,
                                            year: _selectedMonth.year,
                                            month: _selectedMonth.month,
                                            days: isAdd ? parsedDays : -parsedDays,
                                            reason: reasonCtrl.text.trim(),
                                          );
                                      reasonCtrl.clear();
                                      dialogRef.invalidate(adminLeaveAdjustmentsProvider(period));
                                      dialogRef.invalidate(employeeLeaveBalanceProvider);
                                      if (context.mounted) {
                                        ToastService.success(
                                          context,
                                          'Leave balance updated and employee notified.',
                                          title: 'Adjustment Saved',
                                          source: 'Leaves',
                                        );
                                      }
                                    } catch (e) {
                                      if (context.mounted) {
                                        ToastService.error(context, e.toString(), title: 'Error', source: 'Leaves');
                                      }
                                    } finally {
                                      setDialogState(() => isSaving = false);
                                    }
                                  },
                            child: Text(isSaving ? 'Saving...' : (isAdd ? 'Add Paid Leave (+)' : 'Remove Paid Leave (-)')),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Adjustments in ${DateFormat('MMMM yyyy').format(_selectedMonth)}',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        adjustmentsAsync.when(
                          data: (list) {
                            if (list.isEmpty) {
                              return Text(
                                'No admin adjustments for this month yet.',
                                style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54),
                              );
                            }
                            return Column(
                              children: list.map((a) {
                                final d = (a['days'] as num?)?.toDouble() ?? 0.0;
                                final pos = d > 0;
                                return ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: CircleAvatar(
                                    radius: 14,
                                    backgroundColor: (pos ? Colors.green : Colors.red).withValues(alpha: 0.14),
                                    child: Text(
                                      pos ? '+${d % 1 == 0 ? d.toInt() : d}' : '${d % 1 == 0 ? d.toInt() : d}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: pos ? Colors.green : Colors.red,
                                      ),
                                    ),
                                  ),
                                  title: Text('${a['employee_id']} • ${a['reason']}', style: const TextStyle(fontSize: 12)),
                                  trailing: IconButton(
                                    icon: const Icon(LucideIcons.trash2, size: 14, color: Colors.redAccent),
                                    onPressed: () async {
                                      await ref.read(leaveServiceProvider).deleteAdminLeaveAdjustment(a['id'].toString());
                                      dialogRef.invalidate(adminLeaveAdjustmentsProvider(period));
                                      dialogRef.invalidate(employeeLeaveBalanceProvider);
                                    },
                                  ),
                                );
                              }).toList(),
                            );
                          },
                          loading: () => const LinearProgressIndicator(),
                          error: (e, _) => Text('Error: $e', style: const TextStyle(fontSize: 12, color: Colors.red)),
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Close'),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final double width;
  final bool isDark;
  final String title;
  final String value;
  final IconData icon;
  final Color accentColor;
  final bool isActive;
  final bool isHighlighted;
  final VoidCallback onTap;

  const _KpiCard({
    required this.width,
    required this.isDark,
    required this.title,
    required this.value,
    required this.icon,
    required this.accentColor,
    required this.isActive,
    this.isHighlighted = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isActive
        ? accentColor.withValues(alpha: isDark ? 0.12 : 0.04)
        : (isHighlighted
            ? accentColor.withValues(alpha: isDark ? 0.06 : 0.02)
            : (isDark ? const Color(0xFF1E293B) : Colors.white));

    final borderColor = isActive
        ? accentColor.withValues(alpha: isDark ? 0.55 : 0.38)
        : (isHighlighted
            ? accentColor.withValues(alpha: isDark ? 0.30 : 0.20)
            : (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: width,
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: borderColor,
              width: 1.0,
            ),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: accentColor.withValues(alpha: 0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: accentColor, size: 15),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    height: 1.15,
                    leadingDistribution: TextLeadingDistribution.even,
                    color: isActive
                        ? (isDark ? Colors.white : accentColor)
                        : (isDark ? Colors.white70 : const Color(0xFF64748B)),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isHighlighted && !isActive) ...[
                Container(
                  width: 6,
                  height: 6,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(
                    color: accentColor,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
              const SizedBox(width: 4),
              Text(
                value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  height: 1.15,
                  leadingDistribution: TextLeadingDistribution.even,
                  color: isActive
                      ? accentColor
                      : (isDark ? Colors.white : const Color(0xFF0F172A)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Reusable Hover Popup Item with signature progressive blue underline animation ─
class _HoverPopupItem extends StatelessWidget {
  final String label;
  final bool isSelected;
  final bool isDark;

  const _HoverPopupItem({
    required this.label,
    required this.isSelected,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return ApexMenuHoverTile(
      label: label,
      isDark: isDark,
      isSelected: isSelected,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      trailing: isSelected
          ? const Icon(LucideIcons.check, size: 14, color: AppColors.primary)
          : null,
    );
  }
}

