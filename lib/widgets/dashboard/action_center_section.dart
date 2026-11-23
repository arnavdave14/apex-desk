import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/leave_request_model.dart';
import '../../providers/leave_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_motion.dart';
import 'desktop_scroll_propagator.dart';

enum _LeaveTab {
  pending,
  onLeaveToday,
  upcoming,
}

class ActionCenterSection extends ConsumerStatefulWidget {
  const ActionCenterSection({super.key});

  @override
  ConsumerState<ActionCenterSection> createState() =>
      _ActionCenterSectionState();
}

class _ActionCenterSectionState extends ConsumerState<ActionCenterSection> {
  final _scrollController = ScrollController();
  _LeaveTab _selectedTab = _LeaveTab.pending;

  DateTime? _customSelectedOnLeaveDate;
  DateTime get _selectedOnLeaveDate =>
      _customSelectedOnLeaveDate ?? DateTime.now();
  DateTime _selectedUpcomingMonth =
      DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _formatSelectedDateNav(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = target.difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == -1) return 'Yesterday';
    if (diff == 1) return 'Tomorrow';
    return DateFormat('MMM d').format(date);
  }

  String _formatDays(double days) {
    final intDays = days.toInt();
    if (days == intDays.toDouble()) {
      return '$intDays ${intDays == 1 ? "Day" : "Days"}';
    }
    return '$days Days';
  }

  String _formatDateRangeOrUrgency(DateTime fromDate, DateTime toDate) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startDay = DateTime(fromDate.year, fromDate.month, fromDate.day);
    final diffDays = startDay.difference(today).inDays;

    if (diffDays == 0) {
      return 'Starts Today';
    } else if (diffDays == 1) {
      return 'Starts Tomorrow';
    } else {
      final fromStr = DateFormat('dd MMM').format(fromDate);
      final toStr = DateFormat('dd MMM').format(toDate);
      if (fromDate.year == toDate.year &&
          fromDate.month == toDate.month &&
          fromDate.day == toDate.day) {
        return fromStr;
      }
      return '$fromStr – $toStr';
    }
  }

  String _formatRequestedAgo(DateTime appliedOn) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final appliedDay = DateTime(appliedOn.year, appliedOn.month, appliedOn.day);
    final diff = today.difference(appliedDay).inDays;

    if (diff <= 0) {
      return 'Requested today';
    } else if (diff == 1) {
      return 'Requested yesterday';
    } else {
      return 'Requested $diff days ago';
    }
  }

  void _navigateToLeaveDetail(int leaveId) {
    final leavesAsync = ref.read(adminLeavesProvider);
    final allLeaves = leavesAsync.maybeWhen(
      data: (list) => list,
      orElse: () => <LeaveRequestModel>[],
    );
    final leave = allLeaves.where((l) => l.id == leaveId).firstOrNull;
    if (leave != null) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      _showLeaveApplicationDetailsDialog(leave, isDark);
    } else {
      try {
        context.push('/admin/leaves?targetId=$leaveId');
      } catch (_) {}
    }
  }

  void _showLeaveApplicationDetailsDialog(
    LeaveRequestModel leave,
    bool isDark,
  ) {
    final fromStr = DateFormat('dd MMM yyyy').format(leave.fromDate);
    final toStr = DateFormat('dd MMM yyyy').format(leave.toDate);
    final appliedStr =
        DateFormat('dd MMM yyyy, hh:mm a').format(leave.appliedOn);
    final isPending = leave.status.toLowerCase() == 'pending';
    final isExpired = leave.isExpired;
    final canTakeAction = isPending && !isExpired;

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogCtx, _, __) {
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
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
              _buildLeaveStatusBadge(leave.displayStatus),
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

                // Employee details
                _detailRow("Employee Name", leave.employeeName, isDark),
                _detailRow("Employee ID", leave.employeeId, isDark),
                _detailRow("Leave Type", leave.leaveType, isDark),
                _detailRow(
                  "Leave Duration",
                  "$fromStr to $toStr (${leave.totalDays} ${leave.totalDays > 1 ? 'Days' : 'Day'})",
                  isDark,
                ),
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
                    leave.reason.isNotEmpty ? leave.reason : 'No reason provided.',
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white : const Color(0xFF1E293B),
                    ),
                  ),
                ),

                if (leave.reviewedBy != null && leave.reviewedBy!.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _detailRow("Reviewed By", leave.reviewedBy!, isDark),
                  if (leave.reviewedAt != null)
                    _detailRow(
                      "Reviewed At",
                      DateFormat('dd MMM yyyy, hh:mm a').format(leave.reviewedAt!),
                      isDark,
                    ),
                ],

                if (leave.rejectionReason != null &&
                    leave.rejectionReason!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    "Rejection Reason:",
                    style: TextStyle(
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
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text("Close"),
            ),
            if (canTakeAction) ...[
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(dialogCtx).pop();
                  _showRejectLeaveDialog(leave, isDark);
                },
                icon: const Icon(LucideIcons.x, size: 16),
                label: const Text("Reject"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFEF4444),
                  side: const BorderSide(color: Color(0xFFEF4444)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              ElevatedButton.icon(
                onPressed: () async {
                  Navigator.of(dialogCtx).pop();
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
                        backgroundColor: success
                            ? const Color(0xFF10B981)
                            : Colors.red,
                      ),
                    );
                  }
                },
                icon: const Icon(LucideIcons.check, size: 16),
                label: const Text("Approve"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ],
        );
      },
      transitionBuilder: (ctx, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  void _showRejectLeaveDialog(LeaveRequestModel leave, bool isDark) {
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text("Reject Leave Request"),
          content: SizedBox(
            width: 400,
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
                    hintText:
                        "e.g. Critical project deadline, please reschedule...",
                    hintStyle: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                    ),
                    filled: true,
                    fillColor: isDark
                        ? const Color(0xFF0F172A)
                        : const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: isDark
                            ? Colors.white12
                            : const Color(0xFFE2E8F0),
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
                      backgroundColor: success
                          ? const Color(0xFFEF4444)
                          : Colors.red,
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

  Widget _buildLeaveStatusBadge(String status) {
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

  void _navigateToAllLeaves() {
    try {
      context.push('/admin/leaves');
    } catch (_) {}
  }

  Widget _buildOnLeaveDateNavigator(bool isDark) {
    final now = DateTime.now();
    final isToday = _isSameDay(_selectedOnLeaveDate, now);
    final dateLabel = _formatSelectedDateNav(_selectedOnLeaveDate);
    final containerBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textColor = isDark ? Colors.white : const Color(0xFF1E293B);
    final arrowColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // ── Reset to Today button on the LEFT ──
        if (!isToday) ...[
          Semantics(
            label: 'Reset to Today',
            button: true,
            child: InkWell(
              key: const ValueKey('leave_overview_today_reset_button'),
              onTap: () {
                setState(() {
                  _customSelectedOnLeaveDate = null;
                });
              },
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                decoration: BoxDecoration(
                  color: containerBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: borderColor),
                ),
                child: Text(
                  'Today',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],

        // ── Fixed-Width Date Capsule Pill ──
        Container(
          width: 140,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
          decoration: BoxDecoration(
            color: containerBg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Previous date button ‹
              Semantics(
                label: 'Previous Day',
                button: true,
                child: InkWell(
                  key: const ValueKey('leave_overview_prev_date_button'),
                  onTap: () {
                    setState(() {
                      final prevDate = DateTime(
                        _selectedOnLeaveDate.year,
                        _selectedOnLeaveDate.month,
                        _selectedOnLeaveDate.day - 1,
                      );
                      _customSelectedOnLeaveDate =
                          _isSameDay(prevDate, DateTime.now()) ? null : prevDate;
                    });
                  },
                  borderRadius: BorderRadius.circular(999),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      LucideIcons.chevronLeft,
                      size: 13,
                      color: arrowColor,
                    ),
                  ),
                ),
              ),

              // Date Label
              Expanded(
                child: Text(
                  dateLabel,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                    letterSpacing: -0.1,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              // Next date button ›
              Semantics(
                label: 'Next Day',
                button: true,
                child: InkWell(
                  key: const ValueKey('leave_overview_next_date_button'),
                  onTap: () {
                    setState(() {
                      final nextDate = DateTime(
                        _selectedOnLeaveDate.year,
                        _selectedOnLeaveDate.month,
                        _selectedOnLeaveDate.day + 1,
                      );
                      _customSelectedOnLeaveDate =
                          _isSameDay(nextDate, DateTime.now()) ? null : nextDate;
                    });
                  },
                  borderRadius: BorderRadius.circular(999),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      LucideIcons.chevronRight,
                      size: 13,
                      color: arrowColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _changeUpcomingMonth(int delta) {
    setState(() {
      _selectedUpcomingMonth = DateTime(
        _selectedUpcomingMonth.year,
        _selectedUpcomingMonth.month + delta,
        1,
      );
    });
  }

  double _calculateDaysInMonth(
    LeaveRequestModel leave,
    DateTime monthStart,
    DateTime monthEnd,
  ) {
    final from =
        DateTime(leave.fromDate.year, leave.fromDate.month, leave.fromDate.day);
    final to =
        DateTime(leave.toDate.year, leave.toDate.month, leave.toDate.day);

    final overlapStart = from.isBefore(monthStart) ? monthStart : from;
    final overlapEnd = to.isAfter(monthEnd) ? monthEnd : to;

    if (overlapStart.isAfter(overlapEnd)) return 0.0;

    final fullCalendarDays = (to.difference(from).inDays + 1).toDouble();
    final overlapCalendarDays =
        (overlapEnd.difference(overlapStart).inDays + 1).toDouble();

    if (fullCalendarDays <= 1) {
      return leave.totalDays;
    }

    if (leave.totalDays < fullCalendarDays) {
      final proportion = overlapCalendarDays / fullCalendarDays;
      final calculated = (leave.totalDays * proportion).roundToDouble();
      return calculated > 0 ? calculated : 1.0;
    }

    return overlapCalendarDays;
  }

  Widget _buildMonthSelector(bool isDark) {
    final monthLabel = DateFormat('MMMM yyyy').format(_selectedUpcomingMonth);
    final containerBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textColor = isDark ? Colors.white : const Color(0xFF1E293B);
    final arrowColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final now = DateTime.now();
    final isCurrentMonth = _selectedUpcomingMonth.year == now.year &&
        _selectedUpcomingMonth.month == now.month;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // ── Reset to Current Month on the LEFT ──
        if (!isCurrentMonth) ...[
          Semantics(
            label: 'Reset to Current Month',
            button: true,
            child: InkWell(
              key: const ValueKey('upcoming_leaves_current_month_reset_button'),
              onTap: () {
                setState(() {
                  _selectedUpcomingMonth = DateTime(now.year, now.month);
                });
              },
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                decoration: BoxDecoration(
                  color: containerBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: borderColor),
                ),
                child: Text(
                  'This Month',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],

        // ── Fixed-Width Month Capsule Pill ──
        Container(
          width: 146,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
          decoration: BoxDecoration(
            color: containerBg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Previous Month button ‹
              Semantics(
                label: 'Previous Month',
                button: true,
                child: InkWell(
                  key: const ValueKey('upcoming_leaves_prev_month_button'),
                  onTap: () => _changeUpcomingMonth(-1),
                  borderRadius: BorderRadius.circular(999),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      LucideIcons.chevronLeft,
                      size: 13,
                      color: arrowColor,
                    ),
                  ),
                ),
              ),

              // Month Label
              Expanded(
                child: Text(
                  monthLabel,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                    letterSpacing: -0.1,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              // Next Month button ›
              Semantics(
                label: 'Next Month',
                button: true,
                child: InkWell(
                  key: const ValueKey('upcoming_leaves_next_month_button'),
                  onTap: () => _changeUpcomingMonth(1),
                  borderRadius: BorderRadius.circular(999),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      LucideIcons.chevronRight,
                      size: 13,
                      color: arrowColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop = MediaQuery.of(context).size.width > 1000;

    final leavesAsync = ref.watch(adminLeavesProvider);
    final allLeaves = leavesAsync.maybeWhen(
      data: (list) => list,
      orElse: () => <LeaveRequestModel>[],
    );


    // 1. Real Pending Leaves
    final pendingLeaves = allLeaves
        .where((l) => l.status.trim().toLowerCase() == 'pending')
        .toList();

    // 2. Real Approved Leaves covering selected date
    final targetDay = DateTime(
      _selectedOnLeaveDate.year,
      _selectedOnLeaveDate.month,
      _selectedOnLeaveDate.day,
    );
    final onLeaveSelectedLeaves = allLeaves.where((l) {
      if (l.status.trim().toLowerCase() != 'approved') return false;
      final from = DateTime(l.fromDate.year, l.fromDate.month, l.fromDate.day);
      final to = DateTime(l.toDate.year, l.toDate.month, l.toDate.day);
      return !targetDay.isBefore(from) && !targetDay.isAfter(to);
    }).toList();

    // 3. Real Approved Monthly Leaves for Upcoming Leaves tab
    final monthStart = DateTime(
      _selectedUpcomingMonth.year,
      _selectedUpcomingMonth.month,
      1,
    );
    final monthEnd = DateTime(
      _selectedUpcomingMonth.year,
      _selectedUpcomingMonth.month + 1,
      0,
    );

    final monthlyApprovedLeaves = allLeaves.where((l) {
      if (l.status.trim().toLowerCase() != 'approved') return false;
      final from = DateTime(l.fromDate.year, l.fromDate.month, l.fromDate.day);
      final to = DateTime(l.toDate.year, l.toDate.month, l.toDate.day);
      return !from.isAfter(monthEnd) && !to.isBefore(monthStart);
    }).toList();

    final Map<String, List<LeaveRequestModel>> employeeLeavesMap = {};
    final Map<String, String> employeeNameMap = {};

    for (final leave in monthlyApprovedLeaves) {
      final key =
          leave.employeeId.isNotEmpty ? leave.employeeId : leave.employeeName;
      employeeLeavesMap.putIfAbsent(key, () => []).add(leave);
      if (!employeeNameMap.containsKey(key) || employeeNameMap[key]!.isEmpty) {
        employeeNameMap[key] = leave.employeeName.isNotEmpty
            ? leave.employeeName
            : 'Unknown Employee';
      }
    }

    final sortedEmployeeKeys = employeeLeavesMap.keys.toList()
      ..sort((a, b) {
        final nameA = employeeNameMap[a] ?? a;
        final nameB = employeeNameMap[b] ?? b;
        return nameA.toLowerCase().compareTo(nameB.toLowerCase());
      });

    final now = DateTime.now();
    final isSelectedToday = _isSameDay(_selectedOnLeaveDate, now);
    final onLeaveTabLabel = isSelectedToday
        ? 'On Leave Today  ${onLeaveSelectedLeaves.length}'
        : 'On Leave · ${DateFormat('MMM d').format(_selectedOnLeaveDate)}  ${onLeaveSelectedLeaves.length}';

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF10172A).withValues(alpha: 0.78)
                : Colors.white.withValues(alpha: 0.88),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.10)
                  : Colors.white.withValues(alpha: 0.90),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.05),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Top Header: Renamed to Leave Overview ─────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  LucideIcons.calendarDays,
                  color: Color(0xFF6366F1),
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Leave Overview',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                ),
              ),
              const Spacer(),
              if (_selectedTab == _LeaveTab.onLeaveToday)
                _buildOnLeaveDateNavigator(isDark)
              else if (_selectedTab == _LeaveTab.upcoming)
                _buildMonthSelector(isDark),
            ],
          ),

          const SizedBox(height: 14),

          // ── Three Equal 33.33% Tabs in ONE Row ─────────────────────────
          Row(
            children: [
              Expanded(
                child: _LeaveTabButton(
                  label: 'Pending Requests  ${pendingLeaves.length}',
                  isSelected: _selectedTab == _LeaveTab.pending,
                  isDark: isDark,
                  onTap: () {
                    if (_selectedTab != _LeaveTab.pending) {
                      setState(() => _selectedTab = _LeaveTab.pending);
                    }
                  },
                ),
              ),
              Expanded(
                child: _LeaveTabButton(
                  label: onLeaveTabLabel,
                  isSelected: _selectedTab == _LeaveTab.onLeaveToday,
                  isDark: isDark,
                  onTap: () {
                    if (_selectedTab != _LeaveTab.onLeaveToday) {
                      setState(() => _selectedTab = _LeaveTab.onLeaveToday);
                    }
                  },
                ),
              ),
              Expanded(
                child: _LeaveTabButton(
                  label: 'Upcoming Leaves  ${monthlyApprovedLeaves.length}',
                  isSelected: _selectedTab == _LeaveTab.upcoming,
                  isDark: isDark,
                  onTap: () {
                    if (_selectedTab != _LeaveTab.upcoming) {
                      setState(() => _selectedTab = _LeaveTab.upcoming);
                    }
                  },
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // ── Tab Content Area with Internal Scroll ──────────────────────
          Expanded(
            child: DesktopScrollPropagator(
              childController: _scrollController,
              child: ScrollConfiguration(
                behavior:
                    ScrollConfiguration.of(context).copyWith(scrollbars: false),
                child: RawScrollbar(
                  controller: _scrollController,
                  thumbColor: isDark ? Colors.white24 : Colors.black26,
                  radius: const Radius.circular(4),
                  thickness: 4,
                  child: _buildTabContent(
                    isDark: isDark,
                    isDesktop: isDesktop,
                    pendingLeaves: pendingLeaves,
                    onLeaveSelectedLeaves: onLeaveSelectedLeaves,
                    monthlyApprovedLeaves: monthlyApprovedLeaves,
                    employeeLeavesMap: employeeLeavesMap,
                    employeeNameMap: employeeNameMap,
                    sortedEmployeeKeys: sortedEmployeeKeys,
                    monthStart: monthStart,
                    monthEnd: monthEnd,
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 8),

          // ── Bottom Link: View All Details → (Navigates to /admin/leaves) ─
          Align(
            alignment: Alignment.centerRight,
            child: InkWell(
              onTap: _navigateToAllLeaves,
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'View All Details',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? const Color(0xFF818CF8)
                            : const Color(0xFF6366F1),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      LucideIcons.arrowRight,
                      size: 13,
                      color: isDark
                          ? const Color(0xFF818CF8)
                          : const Color(0xFF6366F1),
                    ),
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

  Widget _buildTabContent({
    required bool isDark,
    required bool isDesktop,
    required List<LeaveRequestModel> pendingLeaves,
    required List<LeaveRequestModel> onLeaveSelectedLeaves,
    required List<LeaveRequestModel> monthlyApprovedLeaves,
    required Map<String, List<LeaveRequestModel>> employeeLeavesMap,
    required Map<String, String> employeeNameMap,
    required List<String> sortedEmployeeKeys,
    required DateTime monthStart,
    required DateTime monthEnd,
  }) {
    if (_selectedTab == _LeaveTab.pending) {
      if (pendingLeaves.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  LucideIcons.checkCircle,
                  size: 32,
                  color: Colors.green.shade400,
                ),
                const SizedBox(height: 10),
                Text(
                  'No pending leave requests',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'All leave requests have been reviewed.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
        );
      }

      return ListView.separated(
        controller: _scrollController,
        physics: isDesktop
            ? const ClampingScrollPhysics()
            : const BouncingScrollPhysics(),
        itemCount: pendingLeaves.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final leave = pendingLeaves[index];
          final dateOrUrgency = leave.isExpired
              ? 'Expired'
              : _formatDateRangeOrUrgency(leave.fromDate, leave.toDate);
          final requestedAgo = _formatRequestedAgo(leave.appliedOn);

          return _PendingLeaveCardItem(
            employeeName: leave.employeeName,
            leaveType: leave.leaveType,
            durationStr: _formatDays(leave.totalDays),
            dateOrUrgency: dateOrUrgency,
            requestedAgo: requestedAgo,
            isDark: isDark,
            onTap: () => _navigateToLeaveDetail(leave.id),
          );
        },
      );
    } else if (_selectedTab == _LeaveTab.onLeaveToday) {
      if (onLeaveSelectedLeaves.isEmpty) {
        final isToday = _isSameDay(_selectedOnLeaveDate, DateTime.now());
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  LucideIcons.userCheck,
                  size: 32,
                  color: Colors.blue.shade300,
                ),
                const SizedBox(height: 10),
                Text(
                  isToday
                      ? 'No employees are on leave today'
                      : 'No employees are on leave',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  isToday
                      ? 'All team members are scheduled to be available.'
                      : 'No approved leave is scheduled for this date.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
        );
      }

      return ListView.separated(
        controller: _scrollController,
        physics: isDesktop
            ? const ClampingScrollPhysics()
            : const BouncingScrollPhysics(),
        itemCount: onLeaveSelectedLeaves.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final leave = onLeaveSelectedLeaves[index];
          final fromStr = DateFormat('MMM d').format(leave.fromDate);
          final toStr = DateFormat('MMM d').format(leave.toDate);
          final isSingleDay = leave.fromDate.year == leave.toDate.year &&
              leave.fromDate.month == leave.toDate.month &&
              leave.fromDate.day == leave.toDate.day;
          final dateRange = isSingleDay ? fromStr : '$fromStr – $toStr';

          return _OnLeaveTodayCardItem(
            employeeName: leave.employeeName,
            leaveType: leave.leaveType,
            totalDurationStr: _formatDays(leave.totalDays),
            dateRange: dateRange,
            isDark: isDark,
            onTap: () => _navigateToLeaveDetail(leave.id),
          );
        },
      );
    } else {
      // Upcoming Leaves Tab -> Employee-wise Monthly Leave Overview
      if (sortedEmployeeKeys.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  LucideIcons.calendarClock,
                  size: 32,
                  color: Colors.blue.shade300,
                ),
                const SizedBox(height: 10),
                Text(
                  'No upcoming or recorded leaves',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'No approved leave activity for this month.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
        );
      }

      return ListView.separated(
        controller: _scrollController,
        physics: isDesktop
            ? const ClampingScrollPhysics()
            : const BouncingScrollPhysics(),
        itemCount: sortedEmployeeKeys.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final key = sortedEmployeeKeys[index];
          final empLeaves = employeeLeavesMap[key] ?? [];
          final empName = employeeNameMap[key] ?? key;

          // Calculate month-specific total leave days
          double totalMonthDays = 0;
          for (final l in empLeaves) {
            totalMonthDays +=
                _calculateDaysInMonth(l, monthStart, monthEnd);
          }

          return _EmployeeUpcomingLeaveCardItem(
            employeeName: empName,
            leaves: empLeaves,
            selectedMonth: _selectedUpcomingMonth,
            totalMonthDays: totalMonthDays,
            isDark: isDark,
            onTap: () {
              _showEmployeeMonthLeaveDialog(
                context,
                empName: empName,
                leaves: empLeaves,
                selectedMonth: _selectedUpcomingMonth,
                totalMonthDays: totalMonthDays,
                isDark: isDark,
              );
            },
          );
        },
      );
    }
  }

  void _showEmployeeMonthLeaveDialog(
    BuildContext context, {
    required String empName,
    required List<LeaveRequestModel> leaves,
    required DateTime selectedMonth,
    required double totalMonthDays,
    required bool isDark,
  }) {
    final monthStr = DateFormat('MMMM yyyy').format(selectedMonth);
    final sortedLeaves = List<LeaveRequestModel>.from(leaves)
      ..sort((a, b) => a.fromDate.compareTo(b.fromDate));
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogCtx, _, __) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Container(
            width: 480,
            constraints: const BoxConstraints(maxHeight: 540),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFFE2E8F0),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.12),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Dialog Header ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF6366F1).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          LucideIcons.user,
                          size: 18,
                          color: Color(0xFF6366F1),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              empName,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF1E293B),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Approved Leaves · $monthStr',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    ? Colors.white60
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          LucideIcons.x,
                          size: 18,
                          color:
                              isDark ? Colors.white60 : const Color(0xFF64748B),
                        ),
                        onPressed: () => Navigator.of(dialogCtx).pop(),
                        splashRadius: 18,
                        tooltip: 'Close',
                      ),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : const Color(0xFFF1F5F9),
                ),

                // ── Summary Strip ──
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.04)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${sortedLeaves.length} ${sortedLeaves.length == 1 ? "Leave Record" : "Leave Records"} in $monthStr',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF334155),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF6366F1).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _formatDays(totalMonthDays),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF6366F1),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Leave Records List ──
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    itemCount: sortedLeaves.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (ctx, index) {
                      final leave = sortedLeaves[index];
                      return _buildDialogLeaveItem(
                        leave: leave,
                        today: todayDate,
                        isDark: isDark,
                        onViewDetails: () {
                          Navigator.of(dialogCtx).pop();
                          _navigateToLeaveDetail(leave.id);
                        },
                      );
                    },
                  ),
                ),

                Divider(
                  height: 1,
                  thickness: 1,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : const Color(0xFFF1F5F9),
                ),

                // ── Dialog Bottom Footer ──
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogCtx).pop(),
                        child: Text(
                          'Close',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6366F1),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () {
                          Navigator.of(dialogCtx).pop();
                          _navigateToAllLeaves();
                        },
                        icon: const Icon(LucideIcons.externalLink, size: 13),
                        label: const Text(
                          'Go to Leaves Module',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
      transitionBuilder: (ctx, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  Widget _buildDialogLeaveItem({
    required LeaveRequestModel leave,
    required DateTime today,
    required bool isDark,
    required VoidCallback onViewDetails,
  }) {
    final from =
        DateTime(leave.fromDate.year, leave.fromDate.month, leave.fromDate.day);
    final to =
        DateTime(leave.toDate.year, leave.toDate.month, leave.toDate.day);

    String classificationLabel;
    Color classificationColor;
    IconData classificationIcon;

    if (to.isBefore(today)) {
      classificationLabel = 'Completed';
      classificationColor = isDark ? Colors.white60 : const Color(0xFF64748B);
      classificationIcon = LucideIcons.checkCheck;
    } else if (!today.isBefore(from) && !today.isAfter(to)) {
      classificationLabel = 'Currently Active';
      classificationColor = const Color(0xFF10B981);
      classificationIcon = LucideIcons.userCheck;
    } else {
      classificationLabel = 'Upcoming';
      classificationColor = const Color(0xFF6366F1);
      classificationIcon = LucideIcons.calendarClock;
    }

    final fromStr = DateFormat('MMM d').format(leave.fromDate);
    final toStr = DateFormat('MMM d').format(leave.toDate);
    final isSingleDay =
        from.year == to.year && from.month == to.month && from.day == to.day;
    final dateRangeStr = isSingleDay ? fromStr : '$fromStr – $toStr';
    final durationStr = _formatDays(leave.totalDays);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : const Color(0xFFE2E8F0),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: classificationColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  classificationIcon,
                  size: 14,
                  color: classificationColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  leave.leaveType,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: classificationColor.withValues(
                    alpha: isDark ? 0.15 : 0.08,
                  ),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  classificationLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: classificationColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$dateRangeStr · $durationStr',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
              ),
              InkWell(
                onTap: onViewDetails,
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'View Request',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? const Color(0xFF818CF8)
                              : const Color(0xFF6366F1),
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(
                        LucideIcons.arrowRight,
                        size: 11,
                        color: isDark
                            ? const Color(0xFF818CF8)
                            : const Color(0xFF6366F1),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (leave.reason.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Reason: ${leave.reason.trim()}',
              style: TextStyle(
                fontSize: 11,
                fontStyle: FontStyle.italic,
                color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

/// Three equal 33.33% slots text tab button matching Leave Overview pattern
class _LeaveTabButton extends StatefulWidget {
  final String label;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const _LeaveTabButton({
    required this.label,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_LeaveTabButton> createState() => _LeaveTabButtonState();
}

class _LeaveTabButtonState extends State<_LeaveTabButton> {
  bool _isHovered = false;

  static const _cubicEase = Cubic(0.25, 0.8, 0.25, 1.0);
  static const _animDuration = Duration(milliseconds: 400);

  @override
  Widget build(BuildContext context) {
    final activeColor = widget.isDark ? Colors.white : Colors.black;
    final inactiveColor = widget.isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;

    final isHighlighted = widget.isSelected || _isHovered;
    final textColor = isHighlighted ? activeColor : inactiveColor;
    final isUnderlined = widget.isSelected || _isHovered;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (mounted && !_isHovered) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (mounted && _isHovered) setState(() => _isHovered = false);
      },
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Center(
            child: IntrinsicWidth(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AnimatedDefaultTextStyle(
                    duration: _animDuration,
                    curve: _cubicEase,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.0,
                      fontWeight:
                          widget.isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: textColor,
                      letterSpacing: -0.2,
                    ),
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 2,
                    child: TweenAnimationBuilder<double>(
                      duration: _animDuration,
                      curve: _cubicEase,
                      tween: Tween<double>(
                        begin: 0.0,
                        end: isUnderlined ? 1.0 : 0.0,
                      ),
                      builder: (context, factor, _) {
                        if (factor <= 0.0) return const SizedBox.shrink();
                        return Align(
                          alignment: Alignment.center,
                          child: FractionallySizedBox(
                            widthFactor: factor.clamp(0.0, 1.0),
                            child: Container(
                              decoration: BoxDecoration(
                                color: activeColor,
                                borderRadius: BorderRadius.circular(1),
                              ),
                            ),
                          ),
                        );
                      },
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

/// Compact Pending Leave Request Card Item
class _PendingLeaveCardItem extends StatefulWidget {
  final String employeeName;
  final String leaveType;
  final String durationStr;
  final String dateOrUrgency;
  final String requestedAgo;
  final bool isDark;
  final VoidCallback onTap;

  const _PendingLeaveCardItem({
    required this.employeeName,
    required this.leaveType,
    required this.durationStr,
    required this.dateOrUrgency,
    required this.requestedAgo,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_PendingLeaveCardItem> createState() => _PendingLeaveCardItemState();
}

class _PendingLeaveCardItemState extends State<_PendingLeaveCardItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final defaultBg =
        widget.isDark ? const Color(0xFF0F172A) : Colors.white;
    final hoverBg = widget.isDark
        ? Colors.white.withValues(alpha: 0.04)
        : const Color(0xFFF8FAFC);

    final defaultBorder = widget.isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.05);
    final hoverBorder = widget.isDark
        ? Colors.white.withValues(alpha: 0.12)
        : const Color(0xFF6366F1).withValues(alpha: 0.28);

    final isUrgent = widget.dateOrUrgency == 'Starts Today' ||
        widget.dateOrUrgency == 'Starts Tomorrow';
    final isExpired = widget.dateOrUrgency == 'Expired';
    final badgeColor = isExpired
        ? const Color(0xFFEF4444)
        : (isUrgent
            ? const Color(0xFFEF4444)
            : (widget.isDark
                ? const Color(0xFF818CF8)
                : const Color(0xFF6366F1)));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!_isHovered && mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered && mounted) setState(() => _isHovered = false);
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppMotion.hover,
          curve: AppMotion.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: _isHovered ? hoverBg : defaultBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _isHovered ? hoverBorder : defaultBorder,
              width: 1,
            ),
            boxShadow: [
              if (_isHovered)
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: widget.isDark ? 0.20 : 0.04,
                  ),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                )
              else
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: widget.isDark ? 0.15 : 0.02,
                  ),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          widget.employeeName,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: widget.isDark
                                ? Colors.white
                                : const Color(0xFF1E293B),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            widget.dateOrUrgency,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: badgeColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${widget.leaveType} · ${widget.durationStr}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: widget.isDark
                            ? Colors.white60
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                widget.requestedAgo,
                style: TextStyle(
                  fontSize: 11,
                  color: widget.isDark
                      ? Colors.white38
                      : const Color(0xFF94A3B8),
                ),
              ),
              const SizedBox(width: 6),
              AnimatedOpacity(
                opacity: _isHovered ? 1.0 : 0.4,
                duration: AppMotion.hover,
                child: Transform.translate(
                  offset: Offset(_isHovered ? 2.0 : 0.0, 0),
                  child: Icon(
                    LucideIcons.chevronRight,
                    size: 14,
                    color: _isHovered
                        ? (widget.isDark ? Colors.white70 : const Color(0xFF334155))
                        : (widget.isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact On Leave Today Card Item
class _OnLeaveTodayCardItem extends StatefulWidget {
  final String employeeName;
  final String leaveType;
  final String totalDurationStr;
  final String dateRange;
  final bool isDark;
  final VoidCallback onTap;

  const _OnLeaveTodayCardItem({
    required this.employeeName,
    required this.leaveType,
    required this.totalDurationStr,
    required this.dateRange,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_OnLeaveTodayCardItem> createState() => _OnLeaveTodayCardItemState();
}

class _OnLeaveTodayCardItemState extends State<_OnLeaveTodayCardItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final defaultBg =
        widget.isDark ? const Color(0xFF0F172A) : Colors.white;
    final hoverBg = widget.isDark
        ? Colors.white.withValues(alpha: 0.04)
        : const Color(0xFFF8FAFC);

    final defaultBorder = widget.isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.05);
    final hoverBorder = widget.isDark
        ? Colors.white.withValues(alpha: 0.12)
        : const Color(0xFFCBD5E1);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!_isHovered && mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered && mounted) setState(() => _isHovered = false);
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppMotion.hover,
          curve: AppMotion.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: _isHovered ? hoverBg : defaultBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _isHovered ? hoverBorder : defaultBorder,
              width: 1,
            ),
            boxShadow: [
              if (_isHovered)
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: widget.isDark ? 0.20 : 0.04,
                  ),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                )
              else
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: widget.isDark ? 0.12 : 0.02,
                  ),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(
                  LucideIcons.calendarCheck,
                  size: 14,
                  color: Color(0xFF10B981),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.employeeName,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: widget.isDark
                            ? Colors.white
                            : const Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${widget.leaveType} · ${widget.totalDurationStr}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: widget.isDark
                            ? Colors.white60
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: widget.isDark ? Colors.white10 : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  widget.dateRange,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: widget.isDark ? Colors.white70 : const Color(0xFF475569),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              AnimatedOpacity(
                opacity: _isHovered ? 1.0 : 0.4,
                duration: AppMotion.hover,
                child: Transform.translate(
                  offset: Offset(_isHovered ? 2.0 : 0.0, 0),
                  child: Icon(
                    LucideIcons.chevronRight,
                    size: 14,
                    color: _isHovered
                        ? (widget.isDark ? Colors.white70 : const Color(0xFF334155))
                        : (widget.isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Employee-wise Monthly Leave Item in Upcoming Leaves tab
class _EmployeeUpcomingLeaveCardItem extends StatefulWidget {
  final String employeeName;
  final List<LeaveRequestModel> leaves;
  final DateTime selectedMonth;
  final double totalMonthDays;
  final bool isDark;
  final VoidCallback onTap;

  const _EmployeeUpcomingLeaveCardItem({
    required this.employeeName,
    required this.leaves,
    required this.selectedMonth,
    required this.totalMonthDays,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_EmployeeUpcomingLeaveCardItem> createState() =>
      _EmployeeUpcomingLeaveCardItemState();
}

class _EmployeeUpcomingLeaveCardItemState
    extends State<_EmployeeUpcomingLeaveCardItem> {
  bool _isHovered = false;

  String _formatDays(double days) {
    final intDays = days.toInt();
    if (days == intDays.toDouble()) {
      return '$intDays ${intDays == 1 ? "Day" : "Days"}';
    }
    return '$days Days';
  }

  @override
  Widget build(BuildContext context) {
    final defaultBg =
        widget.isDark ? const Color(0xFF0F172A) : Colors.white;
    final hoverBg = widget.isDark
        ? Colors.white.withValues(alpha: 0.04)
        : const Color(0xFFF8FAFC);

    final defaultBorder = widget.isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.05);
    final hoverBorder = widget.isDark
        ? Colors.white.withValues(alpha: 0.12)
        : const Color(0xFFCBD5E1);

    final recordText = widget.leaves.length == 1
        ? '1 Leave Record'
        : '${widget.leaves.length} Leave Records';

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!_isHovered && mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered && mounted) setState(() => _isHovered = false);
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppMotion.hover,
          curve: AppMotion.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: _isHovered ? hoverBg : defaultBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _isHovered ? hoverBorder : defaultBorder,
              width: 1,
            ),
            boxShadow: [
              if (_isHovered)
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: widget.isDark ? 0.20 : 0.04,
                  ),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                )
              else
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: widget.isDark ? 0.12 : 0.02,
                  ),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(
                  LucideIcons.user,
                  size: 14,
                  color: Color(0xFF6366F1),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.employeeName,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: widget.isDark
                            ? Colors.white
                            : const Color(0xFF1E293B),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$recordText · ${_formatDays(widget.totalMonthDays)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: widget.isDark
                            ? Colors.white60
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // View details indicator
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: widget.isDark
                      ? Colors.white10
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Details',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: widget.isDark
                            ? Colors.white70
                            : const Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(width: 3),
                    Transform.translate(
                      offset: Offset(_isHovered ? 2.0 : 0.0, 0),
                      child: Icon(
                        LucideIcons.chevronRight,
                        size: 12,
                        color: _isHovered
                            ? (widget.isDark
                                ? Colors.white
                                : const Color(0xFF1E293B))
                            : (widget.isDark
                                ? Colors.white54
                                : const Color(0xFF94A3B8)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


