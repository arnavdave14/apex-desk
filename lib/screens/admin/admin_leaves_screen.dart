import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/leave_request_model.dart';
import '../../providers/leave_provider.dart';

class AdminLeavesScreen extends ConsumerStatefulWidget {
  final String? targetId;

  const AdminLeavesScreen({super.key, this.targetId});

  @override
  ConsumerState<AdminLeavesScreen> createState() => _AdminLeavesScreenState();
}

class _AdminLeavesScreenState extends ConsumerState<AdminLeavesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedStatus = 'All';
  String _selectedType = 'All';
  String? _processedTargetId;

  final List<String> _statusFilters = ['All', 'Pending', 'Approved', 'Rejected'];
  final List<String> _typeFilters = [
    'All',
    'Casual Leave',
    'Sick Leave',
    'Earned Leave',
    'Maternity/Paternity',
  ];

  @override
  void initState() {
    super.initState();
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
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Related leave request is no longer available.'),
                backgroundColor: Color(0xFFEF4444),
                behavior: SnackBarBehavior.floating,
              ),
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
    _searchController.dispose();
    super.dispose();
  }

  void _applyFilters() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final leavesAsync = ref.watch(adminLeavesProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(28.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Page Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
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
                  ElevatedButton.icon(
                    onPressed: () => ref.read(adminLeavesProvider.notifier).refresh(),
                    icon: const Icon(LucideIcons.refreshCw, size: 16),
                    label: const Text("Refresh"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // 2. Summary Statistics Cards
              leavesAsync.maybeWhen(
                data: (allLeaves) {
                  final total = allLeaves.length;
                  final pending = allLeaves.where((l) => l.status.toLowerCase() == 'pending').length;
                  final approved = allLeaves.where((l) => l.status.toLowerCase() == 'approved').length;
                  final rejected = allLeaves.where((l) => l.status.toLowerCase() == 'rejected').length;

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

              const SizedBox(height: 24),

              // 3. Search & Filter Bar
              _buildFilterBar(isDark),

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
                        onPressed: () => ref.read(adminLeavesProvider.notifier).refresh(),
                        child: const Text("Retry"),
                      ),
                    ],
                  ),
                ),
                data: (allLeaves) {
                  // Instant Client-side Filter
                  final filtered = allLeaves.where((item) {
                    if (_selectedStatus != 'All') {
                      if (item.status.toLowerCase() != _selectedStatus.toLowerCase()) return false;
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

  Widget _buildFilterBar(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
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
                  fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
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
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
              ),
            ),
            child: PopupMenuButton<String>(
              position: PopupMenuPosition.under,
              offset: const Offset(0, 6),
              elevation: 8,
              constraints: const BoxConstraints(minWidth: 180),
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                ),
              ),
              onSelected: (val) {
                setState(() => _selectedType = val);
              },
              itemBuilder: (context) {
                return _typeFilters.map((t) {
                  final isSelected = t == _selectedType;
                  return PopupMenuItem<String>(
                    value: t,
                    height: 38,
                    child: Text(
                      t,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isSelected
                            ? const Color(0xFF6366F1)
                            : (isDark ? Colors.white : const Color(0xFF0F172A)),
                      ),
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
          const SizedBox(width: 12),

          // Status Filter Dropdown
          Container(
            height: 40,
            constraints: const BoxConstraints(minWidth: 160),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
              ),
            ),
            child: PopupMenuButton<String>(
              position: PopupMenuPosition.under,
              offset: const Offset(0, 6),
              elevation: 8,
              constraints: const BoxConstraints(minWidth: 160),
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                ),
              ),
              onSelected: (val) {
                setState(() => _selectedStatus = val);
              },
              itemBuilder: (context) {
                return _statusFilters.map((s) {
                  final isSelected = s == _selectedStatus;
                  return PopupMenuItem<String>(
                    value: s,
                    height: 38,
                    child: Text(
                      "Status: $s",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isSelected
                            ? const Color(0xFF6366F1)
                            : (isDark ? Colors.white : const Color(0xFF0F172A)),
                      ),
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
        ],
      ),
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

                return DataRow(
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
                    // Applied On
                    DataCell(Text(appliedStr, style: const TextStyle(fontSize: 12.5))),
                    // Status Badge
                    DataCell(_buildStatusBadge(leave.status)),
                    // Action View
                    DataCell(
                      OutlinedButton(
                        onPressed: () => _showLeaveDetailsDialog(leave, isDark),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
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
                  _buildStatusBadge(leave.status),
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
                if (isPending) ...[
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
                      final messenger = ScaffoldMessenger.of(context);
                      final success = await ref
                          .read(adminLeavesProvider.notifier)
                          .approveLeave(leave.id);
                      if (mounted) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              success
                                  ? "Leave request approved successfully!"
                                  : "Failed to approve leave request.",
                            ),
                            backgroundColor: success ? const Color(0xFF10B981) : Colors.red,
                          ),
                        );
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
                final messenger = ScaffoldMessenger.of(context);
                final reason = reasonController.text.trim();
                final success = await ref
                    .read(adminLeavesProvider.notifier)
                    .rejectLeave(leave.id, reason.isNotEmpty ? reason : null);
                if (mounted) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        success
                            ? "Leave request rejected."
                            : "Failed to reject leave request.",
                      ),
                      backgroundColor: success ? const Color(0xFFEF4444) : Colors.red,
                    ),
                  );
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
}

class _KpiCard extends StatefulWidget {
  final double width;
  final bool isDark;
  final String title;
  final String value;
  final IconData icon;
  final Color accentColor;
  final bool isActive;
  final VoidCallback onTap;

  const _KpiCard({
    required this.width,
    required this.isDark,
    required this.title,
    required this.value,
    required this.icon,
    required this.accentColor,
    required this.isActive,
    required this.onTap,
  });

  @override
  State<_KpiCard> createState() => _KpiCardState();
}

class _KpiCardState extends State<_KpiCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final isActive = widget.isActive;
    final accentColor = widget.accentColor;

    final bgColor = isActive
        ? accentColor.withValues(alpha: isDark ? 0.20 : 0.08)
        : (_isHovered
            ? accentColor.withValues(alpha: isDark ? 0.12 : 0.05)
            : (isDark ? const Color(0xFF1E293B) : Colors.white));

    final borderColor = isActive
        ? accentColor
        : (_isHovered
            ? accentColor.withValues(alpha: 0.5)
            : (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)));

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: widget.width,
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: borderColor,
              width: isActive ? 1.5 : (_isHovered ? 1.2 : 1.0),
            ),
            boxShadow: [
              if (isActive)
                BoxShadow(
                  color: accentColor.withValues(alpha: 0.15),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                )
              else if (_isHovered)
                BoxShadow(
                  color: accentColor.withValues(alpha: 0.08),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                )
              else if (!isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(widget.icon, color: accentColor, size: 16),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isActive || _isHovered ? FontWeight.w700 : FontWeight.w600,
                    color: isActive
                        ? (isDark ? Colors.white : accentColor)
                        : (_isHovered
                            ? (isDark ? Colors.white : accentColor)
                            : (isDark ? Colors.white70 : const Color(0xFF64748B))),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                widget.value,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: isActive || _isHovered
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
