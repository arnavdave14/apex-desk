import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';

import '../../theme/app_colors.dart';
import '../../animations/fade_slide_transition.dart';
import '../../models/leave_request_model.dart';
import '../../providers/leave_provider.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/common/custom_overlay_dropdown.dart';
import '../../widgets/common/apex_action_menu.dart';
import '../../widgets/premium/toast_service.dart';

class LeaveScreen extends ConsumerStatefulWidget {
  final String? targetId;

  const LeaveScreen({super.key, this.targetId});

  @override
  ConsumerState<LeaveScreen> createState() => _LeaveScreenState();
}

class _LeaveScreenState extends ConsumerState<LeaveScreen> {
  String _selectedLeaveType = 'Casual Leave';
  DateTime? _fromDate;
  DateTime? _toDate;
  final _reasonCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  bool _isSubmitting = false;
  int? _editingLeaveId;
  String _selectedStatusFilter = 'All';
  String _selectedTypeFilter = 'All';
  late DateTime _selectedMonth;

  int? _highlightedLeaveId;
  String? _processedTargetId;

  static const List<String> _defaultLeaveTypes = [
    'Casual Leave',
    'Sick Leave',
    'Earned Leave',
    'Emergency Leave',
    'Unpaid Leave',
  ];

  static const double _kDesktopCardHeight = 520.0;
  static const double _kDesktopEditingCardHeight = 560.0;
  static const double _kMobileHistoryCardHeight = 440.0;

  int? get _selectedDaysCount {
    if (_fromDate == null || _toDate == null) return null;
    if (_toDate!.isBefore(_fromDate!)) return null;
    return _toDate!.difference(_fromDate!).inDays + 1;
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month);
    _checkTargetId();
  }

  @override
  void didUpdateWidget(covariant LeaveScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.targetId != oldWidget.targetId) {
      _checkTargetId();
    }
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _checkTargetId() {
    final tId = widget.targetId;
    if (tId != null && tId.isNotEmpty && tId != _processedTargetId) {
      _processedTargetId = tId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final leavesAsync = ref.read(employeeLeavesProvider);
        leavesAsync.whenData((leaves) {
          final target = leaves.where((l) => l.id.toString() == tId).firstOrNull;
          if (target != null) {
            setState(() {
              _selectedMonth = DateTime(target.fromDate.year, target.fromDate.month);
              _highlightedLeaveId = target.id;
              _selectedStatusFilter = 'All';
              _selectedTypeFilter = 'All';
            });
            _showLeaveDetailsDialog(target, Theme.of(context).brightness == Brightness.dark);
          }
        });
      });
    }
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

  void _startEdit(LeaveRequestModel leave) {
    setState(() {
      _editingLeaveId = leave.id;
      _selectedLeaveType = leave.leaveType;
      _fromDate = DateTime(leave.fromDate.year, leave.fromDate.month, leave.fromDate.day);
      _toDate = DateTime(leave.toDate.year, leave.toDate.month, leave.toDate.day);
      _reasonCtrl.text = leave.reason;
    });
  }

  void _cancelEdit() {
    setState(() {
      _editingLeaveId = null;
      _selectedLeaveType = 'Casual Leave';
      _fromDate = null;
      _toDate = null;
      _reasonCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final leavesAsync = ref.watch(employeeLeavesProvider);
    final availableLeaveTypes = ref.watch(employeeLeaveTypesProvider).value ?? _defaultLeaveTypes;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Top Header with Title and Month Selector Pill ───────────────
            FadeSlideTransition(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Leave Management',
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : AppColors.textPrimaryLight,
                              letterSpacing: -0.5,
                            ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Track actual approved leave usage and submit applications',
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.white54 : AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                  _buildMonthSelectorPill(isDark),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── 4 Actual Approved Usage Cards (NOT Quotas) ───────────────────
            FadeSlideTransition(
              delay: const Duration(milliseconds: 80),
              child: leavesAsync.when(
                data: (allLeaves) => _buildUsageMetricsRow(allLeaves, isDark),
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (e, _) => Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('Error loading leave stats: $e',
                      style: const TextStyle(color: AppColors.error, fontSize: 12)),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // ── Responsive Layout: Form Card & History Card ──────────────────
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 960;
                final desktopCardHeight = _editingLeaveId != null
                    ? _kDesktopEditingCardHeight
                    : _kDesktopCardHeight;

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 5,
                        child: FadeSlideTransition(
                          delay: const Duration(milliseconds: 140),
                          child: SizedBox(
                            height: desktopCardHeight,
                            child: _buildApplyFormCard(context, isDark, availableLeaveTypes, isWide: true),
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        flex: 6,
                        child: FadeSlideTransition(
                          delay: const Duration(milliseconds: 200),
                          child: SizedBox(
                            height: desktopCardHeight,
                            child: _buildLeaveHistoryCard(context, isDark, availableLeaveTypes),
                          ),
                        ),
                      ),
                    ],
                  );
                } else {
                  return Column(
                    children: [
                      FadeSlideTransition(
                        delay: const Duration(milliseconds: 140),
                        child: _buildApplyFormCard(context, isDark, availableLeaveTypes, isWide: false),
                      ),
                      const SizedBox(height: 20),
                      FadeSlideTransition(
                        delay: const Duration(milliseconds: 200),
                        child: SizedBox(
                          height: _kMobileHistoryCardHeight,
                          child: _buildLeaveHistoryCard(context, isDark, availableLeaveTypes),
                        ),
                      ),
                    ],
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  // ─── Month Selector Pill (< MMMM yyyy >) ─────────────────────────────
  Widget _buildMonthSelectorPill(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(LucideIcons.chevronLeft, size: 16),
            onPressed: _goToPreviousMonth,
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
            color: isDark ? Colors.white70 : const Color(0xFF475569),
            tooltip: 'Previous Month',
          ),
          SizedBox(
            width: 140,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(LucideIcons.calendarDays,
                    size: 14,
                    color: isDark ? AppColors.primary : const Color(0xFF6366F1)),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    DateFormat('MMMM yyyy').format(_selectedMonth),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF1E293B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            icon: const Icon(LucideIcons.chevronRight, size: 16),
            onPressed: _goToNextMonth,
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
            color: isDark ? Colors.white70 : const Color(0xFF475569),
            tooltip: 'Next Month',
          ),
        ],
      ),
    );
  }

  static ({
    bool isPaid,
    String meaning,
    Color color,
    IconData icon,
  }) _leaveTypeMeta(String leaveType) {
    final lt = leaveType.toLowerCase();
    if (lt.contains('casual')) {
      return (
        isPaid: true,
        meaning: 'Short-notice personal time off',
        color: const Color(0xFF6366F1),
        icon: LucideIcons.calendarDays,
      );
    }
    if (lt.contains('sick')) {
      return (
        isPaid: true,
        meaning: 'Medical, illness, or recovery rest',
        color: const Color(0xFFEF4444),
        icon: LucideIcons.cross,
      );
    }
    if (lt.contains('earned') || lt.contains('privilege')) {
      return (
        isPaid: true,
        meaning: 'Accrued/privilege leave for planned breaks',
        color: const Color(0xFF10B981),
        icon: LucideIcons.palmtree,
      );
    }
    if (lt.contains('emergency')) {
      return (
        isPaid: true,
        meaning: 'Urgent unforeseen family/personal emergency',
        color: const Color(0xFFF59E0B),
        icon: LucideIcons.shieldAlert,
      );
    }
    if (lt.contains('unpaid') || lt.contains('lwp')) {
      return (
        isPaid: false,
        meaning: 'Leave Without Pay (daily salary deducted)',
        color: const Color(0xFF64748B),
        icon: LucideIcons.briefcase,
      );
    }
    return (
      isPaid: true,
      meaning: 'Company approved paid leave',
      color: AppColors.primary,
      icon: LucideIcons.calendarCheck,
    );
  }

  static String _formatDays(double val) {
    return val % 1 == 0 ? val.toInt().toString() : val.toStringAsFixed(1);
  }

  static double _clampedDaysInMonth(LeaveRequestModel l, DateTime month) {
    final monthStart = DateTime(month.year, month.month, 1);
    final monthEnd = DateTime(month.year, month.month + 1, 0);
    final lFrom = DateTime(l.fromDate.year, l.fromDate.month, l.fromDate.day);
    final lTo = DateTime(l.toDate.year, l.toDate.month, l.toDate.day);
    if (lTo.isBefore(monthStart) || lFrom.isAfter(monthEnd)) return 0;
    final start = lFrom.isBefore(monthStart) ? monthStart : lFrom;
    final end = lTo.isAfter(monthEnd) ? monthEnd : lTo;
    final totalSpan = (lTo.difference(lFrom).inDays + 1).clamp(1, 3660);
    final overlap = end.difference(start).inDays + 1;
    if (l.totalDays > 0 && l.totalDays < totalSpan) {
      return double.parse(((l.totalDays * overlap) / totalSpan).toStringAsFixed(2));
    }
    return overlap.toDouble();
  }

  // ─── Paid Leave Balance Summary + 5 Usage Cards ────────────────────────────
  Widget _buildUsageMetricsRow(List<LeaveRequestModel> allLeaves, bool isDark) {
    final balanceAsync = ref.watch(
      employeeLeaveBalanceProvider((year: _selectedMonth.year, month: _selectedMonth.month)),
    );
    final settings = ref.watch(companySettingsProvider);

    double casualDays = 0;
    double sickDays = 0;
    double earnedDays = 0;
    double emergencyDays = 0;
    double unpaidDays = 0;
    double pendingDays = 0;

    for (final l in allLeaves) {
      final days = _clampedDaysInMonth(l, _selectedMonth);
      if (days <= 0) continue;
      final status = l.status.toLowerCase();
      if (status == 'pending') {
        pendingDays += days;
        continue;
      }
      if (status != 'approved') continue;

      final type = l.leaveType.toLowerCase();
      if (type.contains('casual')) {
        casualDays += days;
      } else if (type.contains('sick')) {
        sickDays += days;
      } else if (type.contains('earned') || type.contains('privilege')) {
        earnedDays += days;
      } else if (type.contains('emergency')) {
        emergencyDays += days;
      } else if (type.contains('unpaid') || type.contains('lwp')) {
        unpaidDays += days;
      }
    }

    final balance = balanceAsync.value;
    final usageByType = (balance?['usage_by_type'] as Map?)?.cast<String, dynamic>();
    if (usageByType != null) {
      casualDays = (usageByType['casual'] as num?)?.toDouble() ?? casualDays;
      sickDays = (usageByType['sick'] as num?)?.toDouble() ?? sickDays;
      earnedDays = (usageByType['earned'] as num?)?.toDouble() ?? earnedDays;
      emergencyDays = (usageByType['emergency'] as num?)?.toDouble() ?? emergencyDays;
      unpaidDays = (usageByType['unpaid'] as num?)?.toDouble() ?? unpaidDays;
    }

    final double monthlyPaidQuota = (balance?['monthly_paid_quota'] as num?)?.toDouble() ??
        settings.defaultPaidLeaves;
    final double carriedForwardDays = (balance?['carried_forward_days'] as num?)?.toDouble() ?? 0.0;
    final double adminAdjustedDays = (balance?['admin_adjusted_days'] as num?)?.toDouble() ?? 0.0;
    final List<Map<String, dynamic>> adminAdjustments =
        (balance?['admin_adjustments'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final double totalPaidAllowance = (balance?['total_paid_allowance'] as num?)?.toDouble() ??
        monthlyPaidQuota;
    final double paidUsed = (balance?['paid_used'] as num?)?.toDouble() ??
        (casualDays + sickDays + earnedDays + emergencyDays);
    final double paidRemaining = (balance?['paid_remaining'] as num?)?.toDouble() ??
        (totalPaidAllowance - paidUsed).clamp(0.0, double.infinity);
    final double unpaidUsed = (balance?['unpaid_used'] as num?)?.toDouble() ?? unpaidDays;
    final double exceededPaidDays = (balance?['exceeded_paid_days'] as num?)?.toDouble() ??
        (paidUsed - totalPaidAllowance).clamp(0.0, double.infinity);
    final double effectivePending = (balance?['pending_days'] as num?)?.toDouble() ?? pendingDays;
    final bool carryForward = balance?['carry_forward_enabled'] ?? settings.carryForwardLeaves;
    final bool sandwichEnabled = balance?['sandwich_leave_enabled'] ?? settings.sandwichLeaveEnabled;
    final double sandwichDays = (balance?['sandwich_days'] as num?)?.toDouble() ?? 0.0;
    final double progress = totalPaidAllowance > 0
        ? (paidUsed / totalPaidAllowance).clamp(0.0, 1.0)
        : 0.0;

    final cards = [
      _usageCard('Casual Leave', casualDays, isDark),
      _usageCard('Sick Leave', sickDays, isDark),
      _usageCard('Earned Leave', earnedDays, isDark),
      _usageCard('Emergency Leave', emergencyDays, isDark),
      _usageCard('Unpaid Leave', unpaidUsed, isDark),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildPaidBalanceBanner(
          isDark: isDark,
          monthlyPaidQuota: monthlyPaidQuota,
          carriedForwardDays: carriedForwardDays,
          adminAdjustedDays: adminAdjustedDays,
          adminAdjustments: adminAdjustments,
          totalPaidAllowance: totalPaidAllowance,
          paidUsed: paidUsed,
          paidRemaining: paidRemaining,
          unpaidUsed: unpaidUsed,
          exceededPaidDays: exceededPaidDays,
          pendingDays: effectivePending,
          carryForward: carryForward,
          sandwichEnabled: sandwichEnabled,
          sandwichDays: sandwichDays,
          progress: progress,
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 1020) {
              return Row(
                children: [
                  for (int i = 0; i < cards.length; i++) ...[
                    Expanded(child: cards[i]),
                    if (i != cards.length - 1) const SizedBox(width: 12),
                  ],
                ],
              );
            }
            if (constraints.maxWidth >= 650) {
              return Column(
                children: [
                  Row(children: [
                    Expanded(child: cards[0]),
                    const SizedBox(width: 12),
                    Expanded(child: cards[1]),
                    const SizedBox(width: 12),
                    Expanded(child: cards[2]),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: cards[3]),
                    const SizedBox(width: 12),
                    Expanded(child: cards[4]),
                    const SizedBox(width: 12),
                    const Expanded(child: SizedBox()),
                  ]),
                ],
              );
            }
            return Column(
              children: [
                Row(children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: 12),
                  Expanded(child: cards[1]),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: cards[2]),
                  const SizedBox(width: 12),
                  Expanded(child: cards[3]),
                ]),
                const SizedBox(height: 12),
                cards[4],
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        _buildLeaveRulesNoteCard(
          isDark: isDark,
          monthlyQuota: monthlyPaidQuota,
          carryForward: carryForward,
          sandwichEnabled: sandwichEnabled,
        ),
      ],
    );
  }

  Widget _buildPaidBalanceBanner({
    required bool isDark,
    required double monthlyPaidQuota,
    required double carriedForwardDays,
    required double adminAdjustedDays,
    required List<Map<String, dynamic>> adminAdjustments,
    required double totalPaidAllowance,
    required double paidUsed,
    required double paidRemaining,
    required double unpaidUsed,
    required double exceededPaidDays,
    required double pendingDays,
    required bool carryForward,
    required bool sandwichEnabled,
    required double sandwichDays,
    required double progress,
  }) {
    final monthLabel = DateFormat('MMMM yyyy').format(_selectedMonth);
    final hasRemaining = paidRemaining > 0;
    final statusColor = hasRemaining ? const Color(0xFF10B981) : const Color(0xFFF59E0B);
    final totalSalaryCut = unpaidUsed + exceededPaidDays;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white10 : AppColors.primary.withValues(alpha: 0.16),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(LucideIcons.wallet, color: AppColors.primary, size: 16),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Paid Leave Quota • $monthLabel',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        'Paid leaves (Casual, Sick, Earned, Emergency) have no salary cut. Unpaid / LWP or excess days deduct daily salary.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? Colors.white60 : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      carryForward ? 'Carry Forward (Jan–Dec)' : 'Monthly Paid Quota',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                  if (sandwichEnabled)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Sandwich Rule Active',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFD97706),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 7,
              backgroundColor: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
              valueColor: AlwaysStoppedAnimation<Color>(
                paidUsed > totalPaidAllowance ? const Color(0xFFEF4444) : AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 20,
            runSpacing: 8,
            children: [
              _quotaStatChip(
                label: 'Monthly Quota',
                value: '${_formatDays(monthlyPaidQuota)} Days',
                color: AppColors.primary,
                isDark: isDark,
              ),
              if (carryForward)
                _quotaStatChip(
                  label: 'Carried Forward',
                  value: '${_formatDays(carriedForwardDays)} Days',
                  color: const Color(0xFF0EA5E9),
                  isDark: isDark,
                ),
              if (adminAdjustedDays != 0)
                _quotaStatChip(
                  label: 'Admin Adjusted',
                  value: '${adminAdjustedDays > 0 ? '+' : ''}${_formatDays(adminAdjustedDays)} Days',
                  color: adminAdjustedDays > 0 ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                  isDark: isDark,
                ),
              _quotaStatChip(
                label: 'Total Paid Available',
                value: '${_formatDays(totalPaidAllowance)} Days',
                color: const Color(0xFF4F46E5),
                isDark: isDark,
              ),
              _quotaStatChip(
                label: 'Paid Used',
                value: '${_formatDays(paidUsed)} Days',
                color: const Color(0xFF6366F1),
                isDark: isDark,
              ),
              _quotaStatChip(
                label: 'Paid Remaining',
                value: '${_formatDays(paidRemaining)} Days',
                color: hasRemaining ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                isDark: isDark,
              ),
              if (sandwichDays > 0)
                _quotaStatChip(
                  label: 'Sandwich Days',
                  value: '${_formatDays(sandwichDays)} Days',
                  color: const Color(0xFFF59E0B),
                  isDark: isDark,
                ),
              _quotaStatChip(
                label: 'Salary Cut Days',
                value: '${_formatDays(totalSalaryCut)} Days',
                color: totalSalaryCut > 0 ? const Color(0xFFEF4444) : const Color(0xFF64748B),
                isDark: isDark,
              ),
              if (pendingDays > 0)
                _quotaStatChip(
                  label: 'Pending Approval',
                  value: '${_formatDays(pendingDays)} Days',
                  color: const Color(0xFFF59E0B),
                  isDark: isDark,
                ),
            ],
          ),
          if (adminAdjustments.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Admin Leave Adjustments',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  ...adminAdjustments.map((adj) {
                    final d = (adj['days'] as num?)?.toDouble() ?? 0.0;
                    final pos = d > 0;
                    return Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        children: [
                          Icon(
                            pos ? LucideIcons.circlePlus : LucideIcons.circleMinus,
                            size: 13,
                            color: pos ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${pos ? '+' : ''}${_formatDays(d)} day(s) — ${adj['reason'] ?? ''}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isDark ? Colors.white70 : const Color(0xFF334155),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLeaveRulesNoteCard({
    required bool isDark,
    required double monthlyQuota,
    required bool carryForward,
    required bool sandwichEnabled,
  }) {
    final quotaStr = _formatDays(monthlyQuota);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.bookOpen, size: 15, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                'Office Leave Rules & Policy Note',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _policyBullet(
            isDark,
            'Monthly Paid Leave & Carry-Forward:',
            carryForward
                ? 'You earn $quotaStr paid leave(s) every month. Unused paid leaves carry forward from Jan to Dec and reset on Jan 1.'
                : 'You earn $quotaStr paid leave(s) per month (carry-forward is currently disabled by Admin).',
          ),
          _policyBullet(
            isDark,
            'Paid vs. Salary Deduction:',
            'Casual, Sick, Earned, and Emergency leaves are Paid (no salary cut within your available paid balance). Unpaid Leave (LWP) or days beyond your paid balance deduct daily salary.',
          ),
          _policyBullet(
            isDark,
            'Sandwich Leave Policy (${sandwichEnabled ? "Active" : "Inactive"}):',
            sandwichEnabled
                ? 'If you take leave on days immediately before and after weekly offs or holidays (e.g. Friday & Monday), the intervening weekend/holiday days are also counted as leave days.'
                : 'Intervening weekends/holidays between leaves are currently not counted as leave.',
          ),
          _policyBullet(
            isDark,
            'Admin Leave Adjustments:',
            'Any bonus or deducted leave days added or removed by Admin are shown in your Paid Leave Quota card above.',
          ),
        ],
      ),
    );
  }

  Widget _policyBullet(bool isDark, String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '• ',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white70 : const Color(0xFF475569),
            ),
          ),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.35,
                  color: isDark ? Colors.white60 : const Color(0xFF475569),
                ),
                children: [
                  TextSpan(
                    text: '$title ',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  TextSpan(text: body),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _quotaStatChip({
    required String label,
    required String value,
    required Color color,
    required bool isDark,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          '$label: ',
          style: TextStyle(
            fontSize: 12,
            color: isDark ? Colors.white60 : const Color(0xFF64748B),
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }

  Widget _usageCard(String title, double daysTaken, bool isDark) {
    final meta = _leaveTypeMeta(title);
    final color = meta.color;
    final daysStr = _formatDays(daysTaken);
    final monthName = DateFormat('MMM').format(_selectedMonth);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white10 : color.withValues(alpha: 0.18),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(meta.icon, color: color, size: 16),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: (meta.isPaid ? const Color(0xFF10B981) : const Color(0xFFEF4444))
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  meta.isPaid ? 'Paid • No Cut' : 'Unpaid • Cut',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: meta.isPaid ? const Color(0xFF059669) : const Color(0xFFDC2626),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            meta.meaning,
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                daysStr,
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '${daysTaken == 1 ? 'Day' : 'Days'} ($monthName)',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Apply / Edit Leave Form Card ──────────────────────────────────────────
  Widget _buildApplyFormCard(BuildContext context, bool isDark, List<String> availableLeaveTypes, {bool isWide = false}) {
    final selectedDays = _selectedDaysCount;
    final isEditing = _editingLeaveId != null;

    return Container(
      height: isWide ? double.infinity : null,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isEditing
              ? AppColors.warning.withValues(alpha: 0.6)
              : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
          width: isEditing ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: (isEditing ? AppColors.warning : AppColors.primary).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isEditing ? LucideIcons.pencil : LucideIcons.calendarPlus,
                  color: isEditing ? AppColors.warning : AppColors.primary,
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                isEditing ? 'Edit Leave Request' : 'Apply for Leave',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                ),
              ),
              const Spacer(),
              if (selectedDays != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.clock, size: 12, color: AppColors.primary),
                      const SizedBox(width: 4),
                      Text(
                        'Duration: $selectedDays ${selectedDays == 1 ? "Day" : "Days"}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              if (isEditing) ...[
                const SizedBox(width: 8),
                InkWell(
                  onTap: _cancelEdit,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(LucideIcons.x, size: 16, color: isDark ? Colors.white60 : Colors.black54),
                  ),
                ),
              ],
            ],
          ),

          if (isEditing) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.warning.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.info, size: 12, color: AppColors.warning),
                  const SizedBox(width: 6),
                  Text(
                    'Editing pending request. Submit to save changes.',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.amber.shade300 : AppColors.warning,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (isWide)
            Expanded(
              child: SingleChildScrollView(
                child: _buildFormFields(context, isDark, availableLeaveTypes, selectedDays),
              ),
            )
          else
            _buildFormFields(context, isDark, availableLeaveTypes, selectedDays),
          const SizedBox(height: 16),

          // Submit Button
          SizedBox(
            width: double.infinity,
            height: 44,
            child: OutlinedButton(
              onPressed: _isSubmitting ? null : _submitLeave,
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                side: BorderSide(
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                  width: 1.0,
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              ),
              child: _isSubmitting
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        strokeWidth: 2,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          isEditing ? LucideIcons.save : LucideIcons.send,
                          size: 15,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isEditing ? 'Save Changes' : 'Submit Application',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormFields(
    BuildContext context,
    bool isDark,
    List<String> availableLeaveTypes,
    int? selectedDays,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Leave Type
        Text(
          'Leave Type',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white70 : Colors.black87),
        ),
        const SizedBox(height: 6),
        CustomOverlayDropdown<String>(
          label: '',
          value: availableLeaveTypes.contains(_selectedLeaveType)
              ? _selectedLeaveType
              : (availableLeaveTypes.isNotEmpty ? availableLeaveTypes.first : 'Casual Leave'),
          hint: 'Select Leave Type',
          isDark: isDark,
          items: availableLeaveTypes,
          itemLabel: (t) => t,
          onChanged: (v) => setState(() => _selectedLeaveType = v),
        ),
        const SizedBox(height: 10),
        _buildSelectedTypePolicyBanner(isDark, selectedDays),
        const SizedBox(height: 14),

        // Date Pickers Row
        Row(
          children: [
            Expanded(
              child: _datePicker(context, 'From Date', _fromDate, isDark, (d) {
                final picked = DateTime(d.year, d.month, d.day);
                setState(() {
                  _fromDate = picked;
                  if (_toDate != null && _toDate!.isBefore(picked)) _toDate = picked;
                });
              }),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _datePicker(context, 'To Date', _toDate, isDark, (d) {
                final picked = DateTime(d.year, d.month, d.day);
                setState(() {
                  _toDate = picked;
                  if (_fromDate != null && _fromDate!.isAfter(picked)) _fromDate = picked;
                });
              }),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Reason
        Text(
          'Reason for Leave',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white70 : Colors.black87),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _reasonCtrl,
          maxLines: 3,
          style: TextStyle(fontSize: 13, color: isDark ? Colors.white : Colors.black),
          decoration: InputDecoration(
            hintText: 'Describe the reason for your leave application...',
            hintStyle: TextStyle(fontSize: 12.5, color: isDark ? Colors.white70 : Colors.black),
            filled: true,
            fillColor: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.white,
            contentPadding: const EdgeInsets.all(14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: isDark ? Colors.white24 : const Color(0xFFCBD5E1)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: isDark ? Colors.white24 : const Color(0xFFCBD5E1)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSelectedTypePolicyBanner(bool isDark, int? selectedDays) {
    final meta = _leaveTypeMeta(_selectedLeaveType);
    final refDate = _fromDate ?? _selectedMonth;
    final balanceAsync = ref.watch(
      employeeLeaveBalanceProvider((year: refDate.year, month: refDate.month)),
    );
    final balance = balanceAsync.value;
    final double? paidRemaining = (balance?['paid_remaining'] as num?)?.toDouble();
    final int requestedDays = selectedDays ?? 0;
    final bool exceedsPaid = meta.isPaid &&
        paidRemaining != null &&
        requestedDays > 0 &&
        requestedDays > paidRemaining;

    final Color accent = !meta.isPaid
        ? const Color(0xFFEF4444)
        : (exceedsPaid ? const Color(0xFFF59E0B) : const Color(0xFF10B981));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.12 : 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            meta.isPaid
                ? (exceedsPaid ? LucideIcons.triangleAlert : LucideIcons.circleCheck)
                : LucideIcons.info,
            size: 15,
            color: accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meta.isPaid
                      ? 'Paid Leave (No Salary Cut) • ${meta.meaning}'
                      : 'Unpaid Leave / LWP (Salary Deducted) • ${meta.meaning}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                if (meta.isPaid && paidRemaining != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    exceedsPaid
                        ? 'Heads up: You have ${_formatDays(paidRemaining)} paid day(s) left in ${DateFormat('MMM').format(refDate)}. Excess days may be marked Unpaid.'
                        : 'Remaining paid quota for ${DateFormat('MMM yyyy').format(refDate)}: ${_formatDays(paidRemaining)} day(s).',
                    style: TextStyle(
                      fontSize: 11,
                      color: exceedsPaid
                          ? (isDark ? Colors.amber.shade300 : const Color(0xFFB45309))
                          : (isDark ? Colors.white70 : const Color(0xFF475569)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _datePicker(BuildContext context, String label, DateTime? date, bool isDark, ValueChanged<DateTime> onPick) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: isDark ? Colors.white70 : Colors.black87, fontWeight: FontWeight.w600, fontSize: 12)),
        const SizedBox(height: 6),
        InkWell(
          onTap: () async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: context,
              initialDate: date ?? now,
              firstDate: now.subtract(const Duration(days: 90)),
              lastDate: now.add(const Duration(days: 365)),
            );
            if (picked != null) onPick(picked);
          },
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white,
              border: Border.all(color: isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE2E8F0)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.calendarDays, size: 14, color: isDark ? Colors.white70 : Colors.black),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    date != null ? DateFormat('dd MMM yyyy').format(date) : 'Select date',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: date != null ? (isDark ? Colors.white : Colors.black) : (isDark ? Colors.white70 : Colors.black),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ─── Leave History Card ────────────────────────────────────────────────────
  Widget _buildLeaveHistoryCard(BuildContext context, bool isDark, List<String> availableLeaveTypes) {
    return Container(
      height: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Consumer(
        builder: (context, ref, child) {
          final leavesAsync = ref.watch(employeeLeavesProvider);
          return leavesAsync.when(
            data: (docs) {
              // 1. Filter by selected month
              final monthDocs = docs.where((l) {
                return (l.fromDate.year == _selectedMonth.year && l.fromDate.month == _selectedMonth.month) ||
                    (l.toDate.year == _selectedMonth.year && l.toDate.month == _selectedMonth.month);
              }).toList();

              // 2. Filter by status, type, and search query
              final searchQuery = _searchCtrl.text.trim().toLowerCase();
              final filteredDocs = monthDocs.where((leave) {
                if (_selectedStatusFilter != 'All' &&
                    leave.status.toLowerCase() != _selectedStatusFilter.toLowerCase()) {
                  return false;
                }
                if (_selectedTypeFilter != 'All' &&
                    leave.leaveType.toLowerCase() != _selectedTypeFilter.toLowerCase()) {
                  return false;
                }
                if (searchQuery.isNotEmpty) {
                  final inReason = leave.reason.toLowerCase().contains(searchQuery);
                  final inType = leave.leaveType.toLowerCase().contains(searchQuery);
                  if (!inReason && !inType) return false;
                }
                return true;
              }).toList();

              int pendingCount = 0, approvedCount = 0, rejectedCount = 0;
              for (var l in monthDocs) {
                if (l.status == 'Approved') approvedCount++;
                if (l.status == 'Pending') pendingCount++;
                if (l.status == 'Rejected') rejectedCount++;
              }

              final allTypesList = ['All', ...availableLeaveTypes];

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            LucideIcons.history,
                            color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Leave History',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : AppColors.textPrimaryLight,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            '${monthDocs.length}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                      // Type dropdown filter
                      PopupMenuButton<String>(
                        position: PopupMenuPosition.under,
                        offset: const Offset(0, 6),
                        elevation: 8,
                        color: isDark ? const Color(0xFF1E293B) : Colors.white,
                        shape: apexPopupMenuShape(isDark),
                        constraints: const BoxConstraints(minWidth: 135, maxWidth: 135),
                        onSelected: (t) => setState(() => _selectedTypeFilter = t),
                        itemBuilder: (ctx) => allTypesList.map((t) {
                          return PopupMenuItem<String>(
                            value: t,
                            height: 38,
                            padding: EdgeInsets.zero,
                            child: ApexMenuHoverTile(
                              label: t,
                              isDark: isDark,
                              isSelected: _selectedTypeFilter == t,
                            ),
                          );
                        }).toList(),
                        child: Container(
                          width: 135,
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 13),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.10)
                                  : const Color(0xFFCBD5E1),
                              width: 1.2,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  _selectedTypeFilter,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Icon(
                                LucideIcons.chevronDown,
                                size: 14,
                                color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Search & Status Filter Row
                  Row(
                    children: [
                      // Search Bar
                      Expanded(
                        child: SizedBox(
                          height: 36,
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: (_) => setState(() {}),
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                            decoration: InputDecoration(
                              hintText: 'Search by reason or type...',
                              hintStyle: TextStyle(
                                fontSize: 11.5,
                                color: isDark ? Colors.white54 : const Color(0xFF94A3B8),
                              ),
                              prefixIcon: Icon(
                                LucideIcons.search,
                                size: 14,
                                color: isDark ? Colors.white60 : const Color(0xFF64748B),
                              ),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? InkWell(
                                      onTap: () {
                                        _searchCtrl.clear();
                                        setState(() {});
                                      },
                                      borderRadius: BorderRadius.circular(100),
                                      child: Icon(
                                        LucideIcons.x,
                                        size: 13,
                                        color: isDark ? Colors.white60 : const Color(0xFF64748B),
                                      ),
                                    )
                                  : null,
                              isDense: true,
                              filled: true,
                              fillColor: isDark
                                  ? Colors.white.withValues(alpha: 0.04)
                                  : const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(100),
                                borderSide: BorderSide(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.10)
                                      : const Color(0xFFCBD5E1),
                                  width: 1.2,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(100),
                                borderSide: BorderSide(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.10)
                                      : const Color(0xFFCBD5E1),
                                  width: 1.2,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(100),
                                borderSide: BorderSide(
                                  color: isDark
                                      ? AppColors.primary
                                      : const Color(0xFF3B82F6),
                                  width: 1.4,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Status Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _statusFilterChip('All', monthDocs.length, isDark),
                        const SizedBox(width: 6),
                        _statusFilterChip('Approved', approvedCount, isDark, color: const Color(0xFF10B981)),
                        const SizedBox(width: 6),
                        _statusFilterChip('Pending', pendingCount, isDark, color: const Color(0xFFF59E0B)),
                        const SizedBox(width: 6),
                        _statusFilterChip('Rejected', rejectedCount, isDark, color: const Color(0xFFEF4444)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // History Records List
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (Widget child, Animation<double> animation) {
                        return FadeTransition(
                          opacity: CurvedAnimation(parent: animation, curve: Curves.easeInOut),
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0.0, 0.03),
                              end: Offset.zero,
                            ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
                            child: child,
                          ),
                        );
                      },
                      child: filteredDocs.isEmpty
                          ? Center(
                              key: ValueKey('empty_${_selectedStatusFilter}_${_selectedTypeFilter}_$searchQuery'),
                              child: Container(
                                width: double.infinity,
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                                decoration: BoxDecoration(
                                  color: isDark ? Colors.white.withValues(alpha: 0.02) : Colors.black.withValues(alpha: 0.015),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(LucideIcons.calendarX2, size: 36, color: isDark ? Colors.white30 : Colors.black26),
                                    const SizedBox(height: 10),
                                    Text(
                                      'No leave records for ${DateFormat("MMMM yyyy").format(_selectedMonth)}',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: isDark ? Colors.white60 : Colors.black54,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _selectedStatusFilter != 'All' || _selectedTypeFilter != 'All' || searchQuery.isNotEmpty
                                          ? 'Try changing the filters above'
                                          : 'Apply for a leave to see records here',
                                      style: TextStyle(fontSize: 11, color: isDark ? Colors.white38 : Colors.black38),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.builder(
                              key: ValueKey('list_${_selectedStatusFilter}_${_selectedTypeFilter}_$searchQuery'),
                              padding: EdgeInsets.zero,
                              itemCount: filteredDocs.length,
                              itemBuilder: (ctx, i) => _historyItem(context, filteredDocs[i], isDark),
                            ),
                    ),
                  ),
                ],
              );
            },
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
            error: (e, _) => Center(
              child: Text('Error loading leave history: $e',
                  style: const TextStyle(fontSize: 12, color: AppColors.error)),
            ),
          );
        },
      ),
    );
  }

  Widget _statusFilterChip(String label, int count, bool isDark, {Color? color}) {
    return _StatusFilterChipWidget(
      label: label,
      count: count,
      isSelected: _selectedStatusFilter == label,
      isDark: isDark,
      color: color,
      onTap: () => setState(() => _selectedStatusFilter = label),
    );
  }

  // ─── Individual Leave Item with Status-Aware Three-Dot Action Menu ─────────
  Widget _historyItem(BuildContext context, LeaveRequestModel leave, bool isDark) {
    final status = leave.status;
    Color statusColor;
    IconData statusIcon;
    if (status == 'Approved') {
      statusColor = AppColors.success;
      statusIcon = LucideIcons.checkCircle2;
    } else if (status == 'Rejected') {
      statusColor = AppColors.error;
      statusIcon = LucideIcons.xCircle;
    } else {
      statusColor = AppColors.warning;
      statusIcon = LucideIcons.clock;
    }

    final String fromStr = DateFormat('dd MMM').format(leave.fromDate);
    final String toStr = DateFormat('dd MMM yyyy').format(leave.toDate);
    final int days = leave.totalDays.toInt();
    final isHighlighted = _highlightedLeaveId == leave.id;
    final isPending = status == 'Pending';

    // Status-aware actions:
    // PENDING: View Details, Edit, Delete
    // APPROVED / REJECTED: View Details only
    final List<ApexMenuItem<String>> menuItems = [
      const ApexMenuItem(value: 'details', label: 'View Details', icon: LucideIcons.eye),
      if (isPending) ...[
        const ApexMenuItem(value: 'edit', label: 'Edit Request', icon: LucideIcons.pencil),
        const ApexMenuItem(value: 'delete', label: 'Withdraw Request', icon: LucideIcons.trash2, isDestructive: true),
      ],
    ];

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isHighlighted
            ? AppColors.primary.withValues(alpha: 0.08)
            : (isDark ? Colors.white.withValues(alpha: 0.035) : Colors.black.withValues(alpha: 0.018)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isHighlighted
              ? AppColors.primary
              : (_editingLeaveId == leave.id
                  ? AppColors.warning.withValues(alpha: 0.5)
                  : (isDark ? Colors.white12 : const Color(0xFFE2E8F0))),
          width: isHighlighted ? 1.8 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                leave.leaveType,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '$days ${days == 1 ? "day" : "days"}',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ),
              const Spacer(),

              // Status Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: statusColor.withValues(alpha: 0.25)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 11, color: statusColor),
                    const SizedBox(width: 4),
                    Text(status, style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 11)),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Three-Dot Action Menu (ApexActionMenu)
              ApexActionMenu<String>(
                items: menuItems,
                onSelected: (val) {
                  if (val == 'details') {
                    _showLeaveDetailsDialog(leave, isDark);
                  } else if (val == 'edit') {
                    _startEdit(leave);
                  } else if (val == 'delete') {
                    _confirmDelete(context, leave, isDark);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.04),
                    border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                  ),
                  child: Icon(LucideIcons.moreVertical, size: 13, color: isDark ? Colors.white70 : Colors.black87),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Date Range & Applied Date
          Row(
            children: [
              Icon(LucideIcons.calendarRange, size: 12, color: isDark ? Colors.white38 : Colors.black38),
              const SizedBox(width: 5),
              Text(
                '$fromStr - $toStr',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: isDark ? Colors.white70 : Colors.black87),
              ),
              const SizedBox(width: 10),
              Text(
                '• Applied: ${DateFormat("dd MMM").format(leave.appliedOn)}',
                style: TextStyle(fontSize: 10.5, color: isDark ? Colors.white38 : Colors.black45),
              ),
            ],
          ),

          if (leave.reason.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              leave.reason,
              style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white54 : Colors.black54),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],

          if (status == 'Rejected' && leave.rejectionReason != null && leave.rejectionReason!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.alertCircle, size: 12, color: AppColors.error),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Manager Note: ${leave.rejectionReason!}',
                      style: const TextStyle(fontSize: 11, color: AppColors.error, fontWeight: FontWeight.w600),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ─── Leave Details Dialog with Status Timeline ─────────────────────────────
  void _showLeaveDetailsDialog(LeaveRequestModel leave, bool isDark) {
    final status = leave.status;
    Color statusColor;
    IconData statusIcon;
    if (status == 'Approved') {
      statusColor = AppColors.success;
      statusIcon = LucideIcons.checkCircle2;
    } else if (status == 'Rejected') {
      statusColor = AppColors.error;
      statusIcon = LucideIcons.xCircle;
    } else {
      statusColor = AppColors.warning;
      statusIcon = LucideIcons.clock;
    }

    final fromStr = DateFormat('dd MMM yyyy').format(leave.fromDate);
    final toStr = DateFormat('dd MMM yyyy').format(leave.toDate);

    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
        ),
        titlePadding: const EdgeInsets.fromLTRB(22, 20, 22, 10),
        contentPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
        actionsPadding: const EdgeInsets.all(16),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(statusIcon, color: statusColor, size: 18),
                ),
                const SizedBox(width: 10),
                Text(
                  leave.leaveType,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : AppColors.textPrimaryLight,
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: statusColor.withValues(alpha: 0.25)),
              ),
              child: Text(
                status,
                style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 11),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Divider(height: 1),
              const SizedBox(height: 16),

              // Detail Row 1: Duration & Dates
              _detailRow(
                icon: LucideIcons.calendarRange,
                label: 'Duration',
                value: '$fromStr – $toStr (${leave.totalDays.toInt()} ${leave.totalDays == 1 ? "Day" : "Days"})',
                isDark: isDark,
              ),
              const SizedBox(height: 12),

              // Detail Row 2: Applied On
              _detailRow(
                icon: LucideIcons.send,
                label: 'Applied On',
                value: DateFormat('dd MMM yyyy, hh:mm a').format(leave.appliedOn),
                isDark: isDark,
              ),
              const SizedBox(height: 12),

              // Detail Row 3: Reason
              _detailRow(
                icon: LucideIcons.alignLeft,
                label: 'Reason',
                value: leave.reason.isNotEmpty ? leave.reason : 'No reason provided',
                isDark: isDark,
              ),

              if (leave.reviewedBy != null && leave.reviewedBy!.isNotEmpty) ...[
                const SizedBox(height: 12),
                _detailRow(
                  icon: LucideIcons.userCheck,
                  label: 'Reviewed By',
                  value: leave.reviewedBy!,
                  isDark: isDark,
                ),
              ],

              if (leave.rejectionReason != null && leave.rejectionReason!.trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(LucideIcons.alertCircle, size: 14, color: AppColors.error),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Manager Note: ${leave.rejectionReason!}',
                          style: const TextStyle(fontSize: 11.5, color: AppColors.error, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 18),
              Text(
                'Status Timeline',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
              const SizedBox(height: 10),

              // Status Timeline
              _timelineItem(
                title: 'Applied',
                subtitle: DateFormat('dd MMM, hh:mm a').format(leave.appliedOn),
                isDone: true,
                color: AppColors.primary,
                isDark: isDark,
              ),
              _timelineItem(
                title: 'Under Review',
                subtitle: leave.reviewedAt != null
                    ? DateFormat('dd MMM, hh:mm a').format(leave.reviewedAt!)
                    : (status == 'Pending' ? 'Waiting for Manager approval' : 'Reviewed'),
                isDone: status != 'Pending' || leave.reviewedAt != null,
                color: status != 'Pending' ? AppColors.info : AppColors.warning,
                isDark: isDark,
              ),
              _timelineItem(
                title: status == 'Rejected' ? 'Rejected' : 'Approved',
                subtitle: status == 'Approved'
                    ? 'Leave approved'
                    : (status == 'Rejected' ? 'Request was rejected' : 'Pending final decision'),
                isDone: status == 'Approved' || status == 'Rejected',
                isLast: true,
                color: status == 'Approved' ? AppColors.success : (status == 'Rejected' ? AppColors.error : Colors.grey),
                isDark: isDark,
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: isDark ? Colors.white70 : const Color(0xFF475569),
              side: BorderSide(
                color: isDark ? Colors.white70 : const Color(0xFF475569),
                width: 1.0,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            ),
            child: const Text('Close', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _detailRow({required IconData icon, required String label, required String value, required bool isDark}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: isDark ? Colors.white54 : const Color(0xFF64748B)),
        const SizedBox(width: 8),
        SizedBox(
          width: 85,
          child: Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white54 : const Color(0xFF64748B)),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: isDark ? Colors.white : const Color(0xFF1E293B)),
          ),
        ),
      ],
    );
  }

  Widget _timelineItem({
    required String title,
    required String subtitle,
    required bool isDone,
    required Color color,
    required bool isDark,
    bool isLast = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDone ? color : Colors.transparent,
                border: Border.all(color: isDone ? color : (isDark ? Colors.white24 : Colors.black12), width: 1.0),
              ),
              child: isDone ? const Icon(LucideIcons.check, size: 9, color: Colors.white) : null,
            ),
            if (!isLast)
              Container(
                width: 1.5,
                height: 24,
                color: isDone ? color.withValues(alpha: 0.5) : (isDark ? Colors.white12 : Colors.black12),
              ),
          ],
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isDone ? (isDark ? Colors.white : Colors.black87) : (isDark ? Colors.white38 : Colors.black38),
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(fontSize: 10.5, color: isDark ? Colors.white38 : Colors.black45),
              ),
              if (!isLast) const SizedBox(height: 8),
            ],
          ),
        ),
      ],
    );
  }

  // ─── Delete Confirmation ───────────────────────────────────────────────────
  void _confirmDelete(BuildContext context, LeaveRequestModel leave, bool isDark) {
    final String fromStr = DateFormat('dd MMM').format(leave.fromDate);
    final String toStr = DateFormat('dd MMM yyyy').format(leave.toDate);

    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(LucideIcons.trash2, color: AppColors.error, size: 18),
            SizedBox(width: 8),
            Text('Delete Leave Request?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          'Are you sure you want to delete this pending "${leave.leaveType}" request for $fromStr - $toStr?\n\nThis action cannot be undone.',
          style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.black87),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: isDark ? Colors.white70 : const Color(0xFF475569),
              side: BorderSide(
                color: isDark ? Colors.white70 : const Color(0xFF475569),
                width: 1.0,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            ),
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ref.read(employeeLeavesProvider.notifier).deleteLeave(leave.id);
                ref.invalidate(employeeLeaveBalanceProvider);
                if (mounted) {
                  ToastService.success(
                    this.context,
                    'Leave request withdrawn successfully',
                    title: 'Withdrawn',
                    source: 'Leaves',
                  );
                }
              } catch (e) {
                if (mounted) {
                  ToastService.error(
                    this.context,
                    e.toString(),
                    title: 'Withdraw Failed',
                    source: 'Leaves',
                  );
                }
              }
            },
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: AppColors.error,
              side: const BorderSide(color: AppColors.error, width: 1.0),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            ),
            child: const Text('Delete', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // ─── Submit Form with Strict Overlap Validation ────────────────────────────
  void _submitLeave() async {
    if (_fromDate == null || _toDate == null) {
      ToastService.warning(
        context,
        'Please select From Date and To Date.',
        title: 'Missing Dates',
        source: 'Leaves',
      );
      return;
    }

    if (_fromDate!.isAfter(_toDate!)) {
      ToastService.warning(
        context,
        'From Date cannot be after To Date.',
        title: 'Invalid Date Range',
        source: 'Leaves',
      );
      return;
    }

    if (_reasonCtrl.text.trim().isEmpty) {
      ToastService.warning(
        context,
        'Please enter a reason for your leave.',
        title: 'Reason Required',
        source: 'Leaves',
      );
      return;
    }

    // Client-side date overlap check against existing pending and approved leaves
    final leaves = ref.read(employeeLeavesProvider).value ?? [];
    final fromDateNormalized = DateTime(_fromDate!.year, _fromDate!.month, _fromDate!.day);
    final toDateNormalized = DateTime(_toDate!.year, _toDate!.month, _toDate!.day, 23, 59, 59);

    for (var l in leaves) {
      if (l.id == _editingLeaveId) continue;
      if (l.status == 'Rejected') continue;

      final lFrom = DateTime(l.fromDate.year, l.fromDate.month, l.fromDate.day);
      final lTo = DateTime(l.toDate.year, l.toDate.month, l.toDate.day, 23, 59, 59);

      final isOverlapping = lFrom.isBefore(toDateNormalized) && lTo.isAfter(fromDateNormalized);
      if (isOverlapping) {
        final conflictFromStr = DateFormat('dd MMM yyyy').format(l.fromDate);
        final conflictToStr = DateFormat('dd MMM yyyy').format(l.toDate);
        ToastService.error(
          context,
          'Dates conflict with an existing ${l.status} leave (${l.leaveType}) from $conflictFromStr to $conflictToStr.',
          title: 'Schedule Conflict',
          source: 'Leaves',
        );
        return;
      }
    }

    setState(() => _isSubmitting = true);
    try {
      final cleanFrom = DateTime(_fromDate!.year, _fromDate!.month, _fromDate!.day);
      final cleanTo = DateTime(_toDate!.year, _toDate!.month, _toDate!.day);
      final days = cleanTo.difference(cleanFrom).inDays + 1;
      final payload = {
        'leave_type': _selectedLeaveType,
        'from_date': cleanFrom.toIso8601String(),
        'to_date': cleanTo.toIso8601String(),
        'total_days': days.toDouble(),
        'reason': _reasonCtrl.text.trim(),
      };

      final wasEditing = _editingLeaveId != null;
      final service = ref.read(leaveServiceProvider);

      if (wasEditing) {
        await ref.read(employeeLeavesProvider.notifier).updateLeave(_editingLeaveId!, payload);
      } else {
        final newLeave = await service.createEmployeeLeaveRequest(payload);
        ref.read(employeeLeavesProvider.notifier).addLeave(newLeave);
      }
      ref.invalidate(employeeLeaveBalanceProvider);

      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _editingLeaveId = null;
          _fromDate = null;
          _toDate = null;
          _selectedLeaveType = 'Casual Leave';
        });
        _reasonCtrl.clear();
        ToastService.success(
          context,
          wasEditing
              ? 'Leave request updated successfully!'
              : 'Leave application submitted successfully!',
          title: wasEditing ? 'Updated' : 'Submitted',
          source: 'Leaves',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ToastService.error(
          context,
          e.toString(),
          title: 'Submission Failed',
          source: 'Leaves',
        );
      }
    }
  }
}

class _StatusFilterChipWidget extends StatefulWidget {
  final String label;
  final int count;
  final bool isSelected;
  final bool isDark;
  final Color? color;
  final VoidCallback onTap;

  const _StatusFilterChipWidget({
    required this.label,
    required this.count,
    required this.isSelected,
    required this.isDark,
    this.color,
    required this.onTap,
  });

  @override
  State<_StatusFilterChipWidget> createState() => _StatusFilterChipWidgetState();
}

class _StatusFilterChipWidgetState extends State<_StatusFilterChipWidget>
    with SingleTickerProviderStateMixin {
  bool _isHovered = false;
  AnimationController? _bounceController;
  Animation<double>? _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _initAnimation();
  }

  void _initAnimation() {
    _bounceController ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
      reverseDuration: const Duration(milliseconds: 140),
    );
    _scaleAnimation ??= Tween<double>(begin: 1.0, end: 0.93).animate(
      CurvedAnimation(
        parent: _bounceController!,
        curve: Curves.easeInCubic,
        reverseCurve: Curves.easeOutBack,
      ),
    );
  }

  @override
  void dispose() {
    _bounceController?.dispose();
    super.dispose();
  }

  void _handleTap() {
    _bounceController?.forward().then((_) {
      if (mounted) _bounceController?.reverse();
    });
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    _initAnimation();
    final chipColor = widget.color ?? (widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B));

    Color bgColor;
    if (widget.isSelected) {
      bgColor = chipColor.withValues(alpha: widget.isDark ? 0.16 : 0.09);
    } else if (_isHovered) {
      bgColor = widget.isDark ? Colors.white.withValues(alpha: 0.06) : chipColor.withValues(alpha: 0.05);
    } else {
      bgColor = widget.isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC);
    }

    Color borderColor;
    if (widget.isSelected) {
      borderColor = chipColor.withValues(alpha: widget.isDark ? 0.55 : 0.40);
    } else if (_isHovered) {
      borderColor = chipColor.withValues(alpha: widget.isDark ? 0.30 : 0.25);
    } else {
      borderColor = widget.isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFCBD5E1);
    }

    final textColor = widget.isSelected
        ? chipColor
        : (_isHovered
            ? (widget.isDark ? Colors.white : chipColor)
            : (widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)));

    final badgeBg = widget.isSelected
        ? chipColor.withValues(alpha: widget.isDark ? 0.24 : 0.14)
        : (widget.isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFE2E8F0));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _isHovered = true);
        });
      },
      onExit: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _isHovered = false);
        });
      },
      child: GestureDetector(
        onTap: _handleTap,
        behavior: HitTestBehavior.opaque,
        child: ScaleTransition(
          scale: _scaleAnimation ?? const AlwaysStoppedAnimation(1.0),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(100),
              border: Border.all(
                color: borderColor,
                width: 1.1,
              ),
              boxShadow: widget.isSelected
                  ? [
                      BoxShadow(
                        color: chipColor.withValues(alpha: widget.isDark ? 0.22 : 0.12),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : (_isHovered
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: widget.isDark ? 0.15 : 0.04),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  style: TextStyle(
                    fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                  child: Text(widget.label),
                ),
                const SizedBox(width: 5.5),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    style: TextStyle(
                      fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                    child: Text('${widget.count}'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

