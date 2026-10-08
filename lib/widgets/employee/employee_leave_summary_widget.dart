import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../providers/leave_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/impersonation_provider.dart';
import '../../models/leave_request_model.dart';
import '../dashboard/desktop_scroll_propagator.dart';
import '../dashboard/premium_content_card.dart';

/// Employee Leave Overview Widget
/// Displays the logged-in employee's own leave records for the selected month,
/// month selector (‹ Month Year ›), monthly summary calculation (Approved Leave: X Days)
/// with exact cross-month clamping, and bottom "View All Leaves →" navigation.
class EmployeeLeaveSummaryWidget extends ConsumerStatefulWidget {
  const EmployeeLeaveSummaryWidget({super.key});

  @override
  ConsumerState<EmployeeLeaveSummaryWidget> createState() =>
      _EmployeeLeaveSummaryWidgetState();
}

class _EmployeeLeaveSummaryWidgetState
    extends ConsumerState<EmployeeLeaveSummaryWidget> {
  late DateTime _selectedMonth;
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _goToPreviousMonth() {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1);
    });
  }

  void _goToNextMonth() {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
    });
  }

  bool _isLeaveInSelectedMonth(LeaveRequestModel leave, DateTime month) {
    final mStart = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final mEnd = DateTime(month.year, month.month, daysInMonth, 23, 59, 59);

    return leave.fromDate.isBefore(mEnd) &&
        (leave.toDate.isAfter(mStart) || leave.toDate.isAtSameMomentAs(mStart));
  }

  double _calculateDaysInMonth(LeaveRequestModel leave, DateTime month) {
    final start = DateTime(
      leave.fromDate.year,
      leave.fromDate.month,
      leave.fromDate.day,
    );
    final end = DateTime(
      leave.toDate.year,
      leave.toDate.month,
      leave.toDate.day,
    );
    final mStart = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final mEnd = DateTime(month.year, month.month, daysInMonth);

    if (end.isBefore(mStart) || start.isAfter(mEnd)) {
      return 0.0;
    }

    final effStart = start.isBefore(mStart) ? mStart : start;
    final effEnd = end.isAfter(mEnd) ? mEnd : end;

    if (leave.totalDays < 1.0) {
      return leave.totalDays;
    }

    final days = (effEnd.difference(effStart).inDays + 1).toDouble();
    return days.clamp(0.0, leave.totalDays);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final leavesAsync = ref.watch(employeeLeavesProvider);

    final impersonation = ref.watch(impersonationProvider);
    final currentUser = ref.watch(currentUserProvider).value;
    final profile = ref.watch(profileProvider);

    final currentEmpId = impersonation.isImpersonating
        ? (impersonation.impersonatedEmployeeId ?? '')
        : (currentUser?.employeeId ?? profile.employeeId);
    final currentEmpName = impersonation.isImpersonating
        ? (impersonation.impersonatedEmployeeName ?? '')
        : (currentUser?.name ?? profile.name);

    return Container(
      width: double.infinity,
      height: 340,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.05),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header: Leave Overview + [Apply Leave →] ───────────────────
          PremiumCardHeader(
            icon: const Icon(
              LucideIcons.calendarOff,
              color: Color(0xFF6366F1),
              size: 18,
            ),
            title: "Leave Overview",
            iconBackgroundColor: const Color(
              0xFF6366F1,
            ).withValues(alpha: 0.12),
            trailing: TextButton(
              onPressed: () => context.push('/employee/leave'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF6366F1),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text("Apply Leave"),
                  SizedBox(width: 4),
                  Icon(LucideIcons.arrowRight, size: 14),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // ── Data Content ───────────────────────────────────────────────
          Expanded(
            child: leavesAsync.when(
              data: (allLeaves) {
                // Filter strictly to current employee's leaves
                final employeeLeaves = allLeaves.where((l) {
                  final hasEmpId = currentEmpId.trim().isNotEmpty;
                  final hasEmpName = currentEmpName.trim().isNotEmpty;

                  if (!hasEmpId && !hasEmpName) return true;

                  final idMatch = hasEmpId &&
                      l.employeeId.trim().isNotEmpty &&
                      l.employeeId.trim().toLowerCase() ==
                          currentEmpId.trim().toLowerCase();

                  final nameMatch = hasEmpName &&
                      l.employeeName.trim().isNotEmpty &&
                      l.employeeName.trim().toLowerCase() ==
                          currentEmpName.trim().toLowerCase();

                  return idMatch || nameMatch;
                }).toList();

                // Leaves in selected month
                final monthLeaves = employeeLeaves
                    .where((l) => _isLeaveInSelectedMonth(l, _selectedMonth))
                    .toList()
                  ..sort((a, b) => b.fromDate.compareTo(a.fromDate));

                // Calculate total APPROVED days for selected month (only approved, cross-month clamped)
                final approvedMonthLeaves = monthLeaves
                    .where((l) => l.status.trim().toLowerCase() == 'approved')
                    .toList();

                final approvedDays = approvedMonthLeaves.fold<double>(
                  0.0,
                  (sum, l) => sum + _calculateDaysInMonth(l, _selectedMonth),
                );
                final approvedDaysStr = (approvedDays % 1 == 0)
                    ? '${approvedDays.toInt()}'
                    : approvedDays.toStringAsFixed(1);

                return Column(
                  children: [
                    // ── Month Selector + Monthly Summary Bar ─────────────
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.04)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        runSpacing: 6,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              InkWell(
                                onTap: _goToPreviousMonth,
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                    padding: const EdgeInsets.all(4.0),
                                    child: Icon(
                                      LucideIcons.chevronLeft,
                                      size: 16,
                                      color: isDark
                                          ? Colors.white70
                                          : const Color(0xFF475569),
                                    ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              SizedBox(
                                width: 130,
                                child: Center(
                                  child: Text(
                                    DateFormat('MMMM yyyy').format(_selectedMonth),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF1E293B),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              InkWell(
                                onTap: _goToNextMonth,
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                    padding: const EdgeInsets.all(4.0),
                                    child: Icon(
                                      LucideIcons.chevronRight,
                                      size: 16,
                                      color: isDark
                                          ? Colors.white70
                                          : const Color(0xFF475569),
                                    ),
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981).withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: const Color(0xFF10B981).withValues(alpha: 0.22),
                                width: 1.0,
                              ),
                            ),
                            child: Text(
                              'Approved Leave: $approvedDaysStr ${approvedDays == 1 ? "Day" : "Days"}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF059669),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // ── Leave List ───────────────────────────────────────
                    Expanded(
                      child: monthLeaves.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.calendarCheck,
                                    size: 28,
                                    color: isDark
                                        ? Colors.white24
                                        : Colors.black26,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    "No leave records for ${DateFormat('MMMM yyyy').format(_selectedMonth)}",
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white54
                                          : Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : DesktopScrollPropagator(
                              childController: _scrollController,
                              child: ScrollConfiguration(
                                behavior: ScrollConfiguration.of(context)
                                    .copyWith(scrollbars: false),
                                child: RawScrollbar(
                                  controller: _scrollController,
                                  thumbColor: isDark
                                      ? Colors.white24
                                      : Colors.black26,
                                  radius: const Radius.circular(4),
                                  thickness: 4,
                                  child: ListView.separated(
                                    controller: _scrollController,
                                    physics: const ClampingScrollPhysics(),
                                    itemCount: monthLeaves.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 8),
                                    itemBuilder: (context, index) {
                                      final leave = monthLeaves[index];
                                      return _EmployeeLeaveItem(
                                        leave: leave,
                                        isDark: isDark,
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ],
                );
              },
              loading: () => const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF6366F1),
                  ),
                ),
              ),
              error: (err, stack) => Center(
                child: Text(
                  "Unable to load leave details",
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),

          // ── Bottom: View All Leaves → ──────────────────────────────────
          Center(
            child: TextButton(
              onPressed: () => context.push('/employee/leave'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF6366F1),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text("View All Leaves"),
                  SizedBox(width: 4),
                  Icon(LucideIcons.arrowRight, size: 14),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmployeeLeaveItem extends StatelessWidget {
  final LeaveRequestModel leave;
  final bool isDark;

  const _EmployeeLeaveItem({
    required this.leave,
    required this.isDark,
  });

  Color _getStatusColor(String status) {
    final s = status.trim().toLowerCase();
    if (s == 'approved') return const Color(0xFF10B981);
    if (s == 'rejected') return const Color(0xFFEF4444);
    return const Color(0xFFF59E0B); // Pending
  }

  String _formatDateRange(DateTime from, DateTime to, double totalDays) {
    final fromStr = DateFormat('dd MMM').format(from);
    final toStr = DateFormat('dd MMM').format(to);
    final dateStr = (from.year == to.year &&
            from.month == to.month &&
            from.day == to.day)
        ? fromStr
        : '$fromStr – $toStr';
    final daysStr = (totalDays % 1 == 0)
        ? '${totalDays.toInt()} ${totalDays == 1 ? "Day" : "Days"}'
        : '$totalDays Days';
    return '$dateStr · $daysStr';
  }

  String _formatApplied(DateTime applied) {
    return 'Applied · ${DateFormat('dd MMM, hh:mm a').format(applied)}';
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _getStatusColor(leave.status);
    final hasReason = leave.reason.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.025)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Leave Type + Status Badge
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  leave.leaveType,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  leave.status,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),

          // 2. Date Range + Duration
          Text(
            _formatDateRange(leave.fromDate, leave.toDate, leave.totalDays),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white70 : const Color(0xFF475569),
            ),
          ),

          // 3. Reason (if present)
          if (hasReason) ...[
            const SizedBox(height: 4),
            Text(
              'Reason: ${leave.reason.trim()}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w400,
                color: isDark ? Colors.white60 : const Color(0xFF64748B),
              ),
            ),
          ],

          const SizedBox(height: 4),

          // 4. Exact Applied Date + Time
          Text(
            _formatApplied(leave.appliedOn),
            style: TextStyle(
              fontSize: 10,
              color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );
  }
}
