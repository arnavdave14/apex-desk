import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../animations/fade_slide_transition.dart';
import '../../models/attendance_model.dart';
import '../../models/leave_request_model.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/dashboard_provider.dart';
import '../../providers/employee_ui_provider.dart';
import '../../providers/leave_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/attendance_service.dart';
import '../../services/leave_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/attendance/attendance_hero_banner.dart';
import '../../widgets/attendance/team_presence_chart.dart';
import '../../widgets/premium/toast_service.dart';

// ─── Premium SaaS Design Constants ────────────────────────────────────────────
const _kPrimary = Color(0xFF7C5CFF);
const _kSuccess = Color(0xFF10B981);
const _kWarning = Color(0xFFF59E0B);
const _kDanger = Color(0xFFEF4444);
const _kLeave = Color(0xFFA855F7);
const _kHoliday = Color(0xFF64748B);
const _kRadius = 24.0;

class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _calendarKey = GlobalKey();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToCalendar() {
    final targetContext = _calendarKey.currentContext;
    if (targetContext != null) {
      Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  Color get _kCard => Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF1E293B)
      : AppColors.cardLight;
  Color get _kBg => Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF0F172A)
      : AppColors.backgroundLight;
  Color get _kCardBorder => Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF334155)
      : Colors.grey.shade300;
  Color get _kTextSecondary => Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF94A3B8)
      : AppColors.textSecondaryLight;
  Color get _kTextPrimary => Theme.of(context).brightness == Brightness.dark
      ? Colors.white
      : AppColors.textPrimaryLight;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isDesktop = size.width >= 1024;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          SingleChildScrollView(
            controller: _scrollController,
            padding: const EdgeInsets.all(32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Hero Banner with live work clock & punch controls
                FadeSlideTransition(
                  child: Hero(
                    tag: 'attendance-hero',
                    flightShuttleBuilder: (
                      flightContext,
                      animation,
                      flightDirection,
                      fromHeroContext,
                      toHeroContext,
                    ) {
                      return DefaultTextStyle(
                        style: DefaultTextStyle.of(toHeroContext).style,
                        child: toHeroContext.widget,
                      );
                    },
                    child: AttendanceHeroBanner(isDark: isDark),
                  ),
                ),
                const SizedBox(height: 32),

                // 2. Level 2: 4-Card Equal Metric Strip
                FadeSlideTransition(
                  delay: const Duration(milliseconds: 100),
                  child: () {
                    final attendance = ref.watch(attendanceProvider);
                    final summary = attendance.dashboardData?.monthlySummary;
                    final officeSettings = attendance.dashboardData?.officeSettings;
                    final settingsState = ref.watch(companySettingsProvider);
                    final leavesAsync = ref.watch(employeeLeavesProvider);
                    final leavesList = leavesAsync.value ?? <LeaveRequestModel>[];
                    final calendarDays = attendance.dashboardData?.calendarDays ?? <CalendarDayDataModel>[];

                    // 1. Monthly Present
                    final presentDays = summary != null
                        ? '${summary.presentCount} / ${summary.scheduledWorkingDays} Days'
                        : '0 / 0 Days';
                    final attPct = summary != null
                        ? '${summary.attendancePercentage.toStringAsFixed(summary.attendancePercentage.truncateToDouble() == summary.attendancePercentage ? 0 : 1)}%'
                        : '0%';
                    final daysLeft = summary != null
                        ? (summary.scheduledWorkingDays - summary.presentCount).clamp(0, 31)
                        : 0;
                    final presentSub = '$attPct Completed · $daysLeft Days Left';

                    // 2. Leave Balance (Authoritative Backend Policy + Carry-Forward)
                    final nowDt = DateTime.now();
                    final leaveBal = ref
                        .watch(employeeLeaveBalanceProvider((year: nowDt.year, month: nowDt.month)))
                        .value;
                    final allowedLeaves = (leaveBal?['total_paid_allowance'] as num?)?.toDouble() ??
                        (settingsState.defaultPaidLeaves > 0
                            ? settingsState.defaultPaidLeaves
                            : 2.0);
                    final allowedStr = allowedLeaves % 1 == 0
                        ? allowedLeaves.toInt().toString()
                        : allowedLeaves.toStringAsFixed(1);
                    final takenLeaves = (leaveBal?['paid_used'] as num?)?.toDouble() ??
                        (summary?.leaveCount ?? 0).toDouble();
                    final takenStr = takenLeaves % 1 == 0
                        ? takenLeaves.toInt().toString()
                        : takenLeaves.toStringAsFixed(1);
                    final remainingLeaves = (leaveBal?['paid_remaining'] as num?)?.toDouble() ??
                        (allowedLeaves - takenLeaves).clamp(0.0, 999.0);
                    final remStr = remainingLeaves % 1 == 0
                        ? remainingLeaves.toInt().toString()
                        : remainingLeaves.toStringAsFixed(1);
                    final leaveVal = '$takenStr Taken / $remStr Left';
                    final carriedFwd = (leaveBal?['carried_forward_days'] as num?)?.toDouble() ?? 0.0;
                    final leaveSub = carriedFwd > 0
                        ? 'Allowed: $allowedStr (${carriedFwd % 1 == 0 ? carriedFwd.toInt() : carriedFwd} Carried Fwd)'
                        : 'Allowed: $allowedStr Leaves (Policy)';

                    // 3. Punctuality
                    final totalPresent = summary?.presentCount ?? 0;
                    final lateCount = summary?.lateCount ?? 0;
                    final punctualityPct = totalPresent > 0
                        ? (((totalPresent - lateCount).clamp(0, totalPresent) / totalPresent) * 100).round()
                        : 100;
                    final punctualityVal = '$punctualityPct% On-Time';
                    final punctualitySub = lateCount == 0
                        ? 'Perfect Record · 0 Late'
                        : '$lateCount Late Arrival${lateCount > 1 ? 's' : ''}';
                    final punctualityColor = lateCount > 2 ? _kDanger : const Color(0xFF3B82F6);

                    // 4. Avg Daily Hours
                    final avgHoursStr = summary?.avgWorkingHoursStr ?? '0h 00m';
                    final otStr = summary != null ? summary.overtimeDurationStr : '0h 00m';
                    final avgHoursVal = '$avgHoursStr / day';
                    final avgHoursSub = '+$otStr Overtime this month';

                    return LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 960;
                        if (isWide) {
                          return Row(
                            children: [
                              Expanded(
                                child: _buildMiniStatCard(
                                  context,
                                  "Monthly Present",
                                  presentDays,
                                  presentSub,
                                  _kSuccess,
                                  LucideIcons.calendarCheck,
                                  onTap: () => _showMonthlyPresentDialog(
                                    context,
                                    summary,
                                    calendarDays,
                                    isDark,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: _buildMiniStatCard(
                                  context,
                                  "Leave Balance",
                                  leaveVal,
                                  leaveSub,
                                  _kWarning,
                                  LucideIcons.palmtree,
                                  onTap: () => _showLeaveHistoryDialog(
                                    context,
                                    allowedStr,
                                    takenLeaves.round(),
                                    remStr,
                                    leavesList,
                                    isDark,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: _buildMiniStatCard(
                                  context,
                                  "Punctuality",
                                  punctualityVal,
                                  punctualitySub,
                                  punctualityColor,
                                  LucideIcons.alarmCheck,
                                  onTap: () => _showLateArrivalsDialog(
                                    context,
                                    calendarDays.where((d) => d.lateMinutes > 0).toList(),
                                    officeSettings,
                                    punctualityPct,
                                    isDark,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: _buildMiniStatCard(
                                  context,
                                  "Avg Daily Hours",
                                  avgHoursVal,
                                  avgHoursSub,
                                  const Color(0xFF8B5CF6),
                                  LucideIcons.clock,
                                  onTap: () => _showHoursBreakdownDialog(
                                    context,
                                    summary,
                                    attendance.dashboardData?.weeklyAnalytics,
                                    attendance.targetHours,
                                    isDark,
                                  ),
                                ),
                              ),
                            ],
                          );
                        } else {
                          return Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              _buildMiniStatCard(
                                context,
                                "Monthly Present",
                                presentDays,
                                presentSub,
                                _kSuccess,
                                LucideIcons.calendarCheck,
                                width: 220,
                                onTap: () => _showMonthlyPresentDialog(
                                  context,
                                  summary,
                                  calendarDays,
                                  isDark,
                                ),
                              ),
                              _buildMiniStatCard(
                                context,
                                "Leave Balance",
                                leaveVal,
                                leaveSub,
                                _kWarning,
                                LucideIcons.palmtree,
                                width: 220,
                                onTap: () => _showLeaveHistoryDialog(
                                  context,
                                  allowedStr,
                                  takenLeaves.round(),
                                  remStr,
                                  leavesList,
                                  isDark,
                                ),
                              ),
                              _buildMiniStatCard(
                                context,
                                "Punctuality",
                                punctualityVal,
                                punctualitySub,
                                punctualityColor,
                                LucideIcons.alarmCheck,
                                width: 220,
                                onTap: () => _showLateArrivalsDialog(
                                  context,
                                  calendarDays.where((d) => d.lateMinutes > 0).toList(),
                                  officeSettings,
                                  punctualityPct,
                                  isDark,
                                ),
                              ),
                              _buildMiniStatCard(
                                context,
                                "Avg Daily Hours",
                                avgHoursVal,
                                avgHoursSub,
                                const Color(0xFF8B5CF6),
                                LucideIcons.clock,
                                width: 220,
                                onTap: () => _showHoursBreakdownDialog(
                                  context,
                                  summary,
                                  attendance.dashboardData?.weeklyAnalytics,
                                  attendance.targetHours,
                                  isDark,
                                ),
                              ),
                            ],
                          );
                        }
                      },
                    );
                  }(),
                ),
                const SizedBox(height: 32),

                // 3. Level 3: Redesigned Attendance Hub & Policy Section
                if (isDesktop)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Left: Smart Calendar Hub with Integrated Day Inspector (flex: 5)
                      Expanded(
                        flex: 5,
                        child: FadeSlideTransition(
                          delay: const Duration(milliseconds: 200),
                          child: _buildSmartCalendarCard(context),
                        ),
                      ),
                      const SizedBox(width: 24),
                      // Right: Quick Chips + Attendance Overview + Shift Policy (flex: 6)
                      Expanded(
                        flex: 6,
                        child: Column(
                          children: [
                            // ── Quick Access Pill Chips ──────────────────────
                            FadeSlideTransition(
                              delay: const Duration(milliseconds: 230),
                              child: _buildQuickAccessChips(context),
                            ),
                            const SizedBox(height: 16),
                            FadeSlideTransition(
                              delay: const Duration(milliseconds: 250),
                              child: TeamPresenceChart(isDark: isDark),
                            ),
                            const SizedBox(height: 24),
                            FadeSlideTransition(
                              delay: const Duration(milliseconds: 300),
                              child: _buildShiftPolicyCard(context),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                else
                  Column(
                    children: [
                      FadeSlideTransition(
                        delay: const Duration(milliseconds: 200),
                        child: _buildSmartCalendarCard(context),
                      ),
                      const SizedBox(height: 20),
                      FadeSlideTransition(
                        delay: const Duration(milliseconds: 225),
                        child: _buildQuickAccessChips(context),
                      ),
                      const SizedBox(height: 20),
                      FadeSlideTransition(
                        delay: const Duration(milliseconds: 250),
                        child: TeamPresenceChart(isDark: isDark),
                      ),
                      const SizedBox(height: 24),
                      FadeSlideTransition(
                        delay: const Duration(milliseconds: 300),
                        child: _buildShiftPolicyCard(context),
                      ),
                    ],
                  ),

              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(
    BuildContext context,
    Widget child, {
    Key? key,
    double? width,
    EdgeInsetsGeometry? padding,
  }) {
    return Container(
      key: key,
      width: width,
      padding: padding ?? const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(_kRadius),
        border: Border.all(color: _kCardBorder.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _buildMiniStatCard(
    BuildContext context,
    String title,
    String value,
    String subtitle,
    Color color,
    IconData icon, {
    double? width,
    VoidCallback? onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        hoverColor: color.withValues(alpha: 0.05),
        splashFactory: NoSplash.splashFactory,
        splashColor: Colors.transparent,
        child: Container(
          width: width,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            color: _kCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _kCardBorder.withValues(alpha: 0.55)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Icon(icon, color: color, size: 14),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: color,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onTap != null)
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: _kTextSecondary.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        LucideIcons.chevronRight,
                        size: 13,
                        color: _kTextSecondary.withValues(alpha: 0.6),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 19,
                  color: _kTextPrimary,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: _kTextSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSmartCalendarCard(BuildContext context) {
    return _buildCard(
      context,
      LiveCalendar(isDark: Theme.of(context).brightness == Brightness.dark),
      key: _calendarKey,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    );
  }

  // ─── Interactive Drilldown Modals ──────────────────────────────────────────

  void _showMonthlyPresentDialog(
    BuildContext context,
    MonthlySummaryStatsModel? summary,
    List<CalendarDayDataModel> calendarDays,
    bool isDark,
  ) {
    final presentCount = summary?.presentCount ?? 0;
    final scheduledDays = summary?.scheduledWorkingDays ?? 0;
    final attPct = summary?.attendancePercentage ?? 0.0;
    final absentCount = summary?.absentCount ?? 0;
    final lateCount = summary?.lateCount ?? 0;
    final leaveCount = summary?.leaveCount ?? 0;

    showDialog(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _kCardBorder.withValues(alpha: 0.6)),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _kSuccess.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(LucideIcons.calendarCheck, color: _kSuccess, size: 22),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Monthly Attendance Overview",
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: _kTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            "Scheduled: $scheduledDays Days · Current Month",
                            style: TextStyle(
                              fontSize: 12,
                              color: _kTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 18),
                      color: _kTextSecondary,
                      splashRadius: 18,
                      onPressed: () => Navigator.of(dialogCtx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Attendance Rate Ribbon
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _kSuccess.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _kSuccess.withValues(alpha: 0.2)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            "Attendance Completion Rate",
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _kTextPrimary,
                            ),
                          ),
                          Text(
                            "${attPct.toStringAsFixed(1)}%",
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: _kSuccess,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: (attPct / 100).clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: isDark ? Colors.black26 : Colors.grey.shade200,
                          valueColor: const AlwaysStoppedAnimation<Color>(_kSuccess),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 4-Card Mini Grid
                Row(
                  children: [
                    Expanded(
                      child: _buildMetricTile(
                        label: "Present",
                        val: "$presentCount Days",
                        color: _kSuccess,
                        icon: LucideIcons.checkCircle2,
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildMetricTile(
                        label: "Late Arrival",
                        val: "$lateCount Days",
                        color: _kWarning,
                        icon: LucideIcons.alarmClock,
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _buildMetricTile(
                        label: "Leaves",
                        val: "$leaveCount Days",
                        color: _kLeave,
                        icon: LucideIcons.palmtree,
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildMetricTile(
                        label: "Absents",
                        val: "$absentCount Days",
                        color: _kDanger,
                        icon: LucideIcons.alertCircle,
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogCtx).pop(),
                      child: const Text("Close"),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kSuccess,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                      onPressed: () {
                        Navigator.of(dialogCtx).pop();
                        _scrollToCalendar();
                      },
                      icon: const Icon(LucideIcons.calendarDays, size: 16),
                      label: const Text("View in Calendar", style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showLeaveHistoryDialog(
    BuildContext context,
    String allowedStr,
    int takenLeaves,
    String remStr,
    List<LeaveRequestModel> leaves,
    bool isDark,
  ) {
    showDialog(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _kCardBorder.withValues(alpha: 0.6)),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540, maxHeight: 620),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _kWarning.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(LucideIcons.palmtree, color: _kWarning, size: 22),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Leave Balance & History",
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: _kTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            "Company Leave Policy & Attendance Records",
                            style: TextStyle(
                              fontSize: 12,
                              color: _kTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 18),
                      color: _kTextSecondary,
                      splashRadius: 18,
                      onPressed: () => Navigator.of(dialogCtx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Top Balance Ribbon
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: _kWarning.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _kWarning.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildLeaveMetricCol("Allowed (Policy)", "$allowedStr Days", _kPrimary),
                      Container(height: 32, width: 1, color: _kCardBorder),
                      _buildLeaveMetricCol("Taken (Month)", "$takenLeaves Days", _kWarning),
                      Container(height: 32, width: 1, color: _kCardBorder),
                      _buildLeaveMetricCol("Remaining", "$remStr Days", _kSuccess),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                Text(
                  "Recent Leave Applications",
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _kTextPrimary,
                  ),
                ),
                const SizedBox(height: 10),

                Flexible(
                  child: leaves.isEmpty
                      ? Container(
                          padding: const EdgeInsets.all(28),
                          alignment: Alignment.center,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LucideIcons.calendarOff, size: 36, color: _kTextSecondary.withValues(alpha: 0.5)),
                              const SizedBox(height: 12),
                              Text(
                                "No leave records found",
                                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: _kTextPrimary),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                "You haven't taken any leaves yet. Full balance available!",
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 11.5, color: _kTextSecondary),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: leaves.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final leave = leaves[index];
                            final statusLower = leave.status.toLowerCase();
                            final isApproved = statusLower == 'approved';
                            final isPending = statusLower == 'pending';
                            final statusColor = isApproved
                                ? _kSuccess
                                : (isPending ? _kWarning : _kDanger);
                            final fromStr = DateFormat('dd MMM').format(leave.fromDate);
                            final toStr = DateFormat('dd MMM yyyy').format(leave.toDate);
                            final dateRange = leave.fromDate.isAtSameMomentAs(leave.toDate)
                                ? DateFormat('dd MMM yyyy').format(leave.fromDate)
                                : '$fromStr – $toStr';

                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: _kCardBorder.withValues(alpha: 0.5)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: statusColor.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(LucideIcons.calendar, size: 16, color: statusColor),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              dateRange,
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 13,
                                                color: _kTextPrimary,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: _kPrimary.withValues(alpha: 0.1),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                "${leave.totalDays} Day${leave.totalDays > 1 ? 's' : ''}",
                                                style: const TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: _kPrimary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (leave.reason.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            leave.reason,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: _kTextSecondary,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: statusColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                                    ),
                                    child: Text(
                                      leave.status.toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        color: statusColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 20),

                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogCtx).pop(),
                      child: const Text("Close"),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kWarning,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                      onPressed: () {
                        Navigator.of(dialogCtx).pop();
                        _showApplyLeaveDialog(context);
                      },
                      icon: const Icon(LucideIcons.plus, size: 16),
                      label: const Text("Apply for Leave", style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showApplyLeaveDialog(BuildContext context) {
    DateTime? fromDate;
    DateTime? toDate;
    final reasonCtrl = TextEditingController();
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          backgroundColor: _kCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: _kCardBorder.withValues(alpha: 0.6)),
          ),
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _kWarning.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(LucideIcons.calendarPlus, color: _kWarning, size: 20),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Apply for Leave",
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: _kTextPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              "Submit a leave request for Admin review",
                              style: TextStyle(fontSize: 12, color: _kTextSecondary),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.x, size: 18),
                        color: _kTextSecondary,
                        splashRadius: 18,
                        onPressed: () => Navigator.of(dialogCtx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: fromDate ?? DateTime.now(),
                              firstDate: DateTime.now().subtract(const Duration(days: 30)),
                              lastDate: DateTime.now().add(const Duration(days: 365)),
                            );
                            if (picked != null) {
                              setDialogState(() {
                                fromDate = picked;
                                if (toDate == null || toDate!.isBefore(fromDate!)) {
                                  toDate = picked;
                                }
                              });
                            }
                          },
                          icon: const Icon(LucideIcons.calendar, size: 15),
                          label: Text(
                            fromDate != null ? DateFormat('dd MMM yyyy').format(fromDate!) : "From Date",
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: toDate ?? (fromDate ?? DateTime.now()),
                              firstDate: fromDate ?? DateTime.now().subtract(const Duration(days: 30)),
                              lastDate: DateTime.now().add(const Duration(days: 365)),
                            );
                            if (picked != null) {
                              setDialogState(() => toDate = picked);
                            }
                          },
                          icon: const Icon(LucideIcons.calendar, size: 15),
                          label: Text(
                            toDate != null ? DateFormat('dd MMM yyyy').format(toDate!) : "To Date",
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  Text(
                    "Reason for Leave *",
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _kTextPrimary),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: reasonCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: "Enter the reason for taking leave...",
                      hintStyle: TextStyle(fontSize: 12, color: Colors.grey.withValues(alpha: 0.7)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.all(12),
                    ),
                  ),
                  const SizedBox(height: 24),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: isSubmitting ? null : () => Navigator.of(dialogCtx).pop(),
                        child: const Text("Cancel"),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _kWarning,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                if (fromDate == null || toDate == null || reasonCtrl.text.trim().isEmpty) {
                                  ToastService.warning(
                                    context,
                                    "Please select dates and enter a reason.",
                                    title: 'Missing Details',
                                    source: 'Leave Request',
                                  );
                                  return;
                                }
                                setDialogState(() => isSubmitting = true);
                                try {
                                  final days = toDate!.difference(fromDate!).inDays + 1;
                                  final payload = {
                                    'leave_type': 'Leave',
                                    'from_date': fromDate!.toIso8601String(),
                                    'to_date': toDate!.toIso8601String(),
                                    'total_days': days.toDouble(),
                                    'reason': reasonCtrl.text.trim(),
                                  };
                                  await LeaveService().createEmployeeLeaveRequest(payload);
                                  if (context.mounted) {
                                    Navigator.of(dialogCtx).pop();
                                    ToastService.success(
                                      context,
                                      "Leave application submitted successfully.",
                                      title: 'Submitted',
                                      source: 'Leave Request',
                                    );
                                    ref.read(employeeLeavesProvider.notifier).refresh();
                                    ref.read(attendanceProvider.notifier).refreshDashboard();
                                  }
                                } catch (e) {
                                  if (context.mounted) {
                                    setDialogState(() => isSubmitting = false);
                                    ToastService.error(
                                      context,
                                      e.toString(),
                                      title: 'Submission Failed',
                                      source: 'Leave Request',
                                    );
                                  }
                                }
                              },
                        icon: isSubmitting
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(LucideIcons.send, size: 15),
                        label: Text(isSubmitting ? "Submitting..." : "Submit Leave"),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showLateArrivalsDialog(
    BuildContext context,
    List<CalendarDayDataModel> lateDays,
    OfficeSettingsDataModel? officeSettings,
    int punctualityPct,
    bool isDark,
  ) {
    final graceMins = officeSettings?.lateGraceMinutes ?? 15;
    final scheduledStart = officeSettings?.workDayStart ?? "09:00";

    showDialog(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _kCardBorder.withValues(alpha: 0.6)),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540, maxHeight: 600),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (lateDays.length > 2 ? _kDanger : const Color(0xFF3B82F6)).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        LucideIcons.alarmCheck,
                        color: lateDays.length > 2 ? _kDanger : const Color(0xFF3B82F6),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Punctuality & Late Arrivals",
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: _kTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            "Shift Start: $scheduledStart · Grace Policy: ${graceMins}m",
                            style: TextStyle(
                              fontSize: 12,
                              color: _kTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 18),
                      color: _kTextSecondary,
                      splashRadius: 18,
                      onPressed: () => Navigator.of(dialogCtx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: (punctualityPct >= 90 ? _kSuccess : _kWarning).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: (punctualityPct >= 90 ? _kSuccess : _kWarning).withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "On-Time Arrival Rate",
                              style: TextStyle(fontSize: 12, color: _kTextSecondary),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              "$punctualityPct% On-Time",
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: punctualityPct >= 90 ? _kSuccess : _kWarning,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: (lateDays.isEmpty ? _kSuccess : _kDanger).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          "${lateDays.length} Late Arrival${lateDays.length == 1 ? '' : 's'}",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: lateDays.isEmpty ? _kSuccess : _kDanger,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                Text(
                  "Recorded Late Arrival Dates",
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _kTextPrimary,
                  ),
                ),
                const SizedBox(height: 10),

                Flexible(
                  child: lateDays.isEmpty
                      ? Container(
                          padding: const EdgeInsets.all(28),
                          alignment: Alignment.center,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.sparkles, size: 36, color: _kSuccess),
                              const SizedBox(height: 12),
                              Text(
                                "Zero Late Arrivals! 🎉",
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: _kTextPrimary),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                "Your punctuality record is clean. You arrived on time for all shifts.",
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12, color: _kTextSecondary),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: lateDays.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final day = lateDays[index];
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: _kCardBorder.withValues(alpha: 0.5)),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: _kDanger.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(LucideIcons.timerOff, size: 16, color: _kDanger),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          day.fullDayName.isNotEmpty
                                              ? "${day.fullDayName}, ${day.date}"
                                              : day.date,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                            color: _kTextPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          "Arrived at ${day.checkIn} (Late by ${day.lateMinutes} mins)",
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: _kDanger,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFF3B82F6),
                                      side: BorderSide(color: const Color(0xFF3B82F6).withValues(alpha: 0.4)),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    onPressed: () {
                                      Navigator.of(dialogCtx).pop();
                                      _showRegularizationDialog(context, day);
                                    },
                                    icon: const Icon(LucideIcons.fileEdit, size: 13),
                                    label: const Text(
                                      "Regularize",
                                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 20),

                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogCtx).pop(),
                    child: const Text("Close"),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showRegularizationDialog(
    BuildContext context,
    CalendarDayDataModel day,
  ) {
    final reasonController = TextEditingController();
    final isMissingCheckout = day.checkOut == '--' || day.checkOut.trim().isEmpty;
    TimeOfDay selectedPunchOut = const TimeOfDay(hour: 18, minute: 30);
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          backgroundColor: _kCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: _kCardBorder.withValues(alpha: 0.6)),
          ),
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF3B82F6).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(LucideIcons.fileEdit, color: Color(0xFF3B82F6), size: 20),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isMissingCheckout ? "Missing Punch-Out Regularization" : "Request Regularization",
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: _kTextPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              "Date: ${day.date} · Arrived: ${day.checkIn}",
                              style: TextStyle(fontSize: 12, color: _kTextSecondary),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.x, size: 18),
                        color: _kTextSecondary,
                        splashRadius: 18,
                        onPressed: () => Navigator.of(dialogCtx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _kWarning.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _kWarning.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.info, size: 16, color: _kWarning),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            isMissingCheckout
                                ? "You did not punch out on this date. Select your actual leaving time so Admin can review and regularize your hours."
                                : "This request will be sent to Admin for approval to regularize attendance on ${day.date}.",
                            style: TextStyle(fontSize: 12, color: _kTextPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    "Requested Punch-Out (Leaving Time) *",
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _kTextPrimary),
                  ),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: selectedPunchOut,
                      );
                      if (picked != null) {
                        setDialogState(() => selectedPunchOut = picked);
                      }
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        border: Border.all(color: _kCardBorder),
                        borderRadius: BorderRadius.circular(10),
                        color: _kBg.withValues(alpha: 0.5),
                      ),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.clock, size: 16, color: Color(0xFF3B82F6)),
                          const SizedBox(width: 10),
                          Text(
                            selectedPunchOut.format(context),
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _kTextPrimary),
                          ),
                          const Spacer(),
                          const Text(
                            "Change Time",
                            style: TextStyle(fontSize: 12, color: Color(0xFF3B82F6), fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    "Reason for Regularization *",
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _kTextPrimary),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: reasonController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: isMissingCheckout
                          ? "e.g. Forgot to punch out before leaving the office..."
                          : "e.g. Metro delay, heavy rain / traffic, or client visit...",
                      hintStyle: TextStyle(fontSize: 12, color: Colors.grey.withValues(alpha: 0.7)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.all(12),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: isSubmitting ? null : () => Navigator.of(dialogCtx).pop(),
                        child: const Text("Cancel"),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF3B82F6),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                final reason = reasonController.text.trim();
                                if (reason.isEmpty) {
                                  ToastService.warning(
                                    context,
                                    "Please write a reason for regularization.",
                                    title: 'Missing Reason',
                                    source: 'Attendance',
                                  );
                                  return;
                                }
                                setDialogState(() => isSubmitting = true);
                                final dateParsed = DateTime.tryParse(day.date) ?? DateTime.now();
                                final reqPunchOut = DateTime(
                                  dateParsed.year,
                                  dateParsed.month,
                                  dateParsed.day,
                                  selectedPunchOut.hour,
                                  selectedPunchOut.minute,
                                );
                                final err = await AttendanceService().submitRegularizationRequest(
                                  attendanceDate: dateParsed,
                                  requestedPunchOut: reqPunchOut,
                                  reason: reason,
                                );
                                if (context.mounted) {
                                  Navigator.of(dialogCtx).pop();
                                  if (err == null) {
                                    ToastService.success(
                                      context,
                                      "Regularization request submitted successfully to Admin.",
                                      title: 'Submitted',
                                      source: 'Attendance',
                                    );
                                    ref.read(attendanceProvider.notifier).refreshDashboard();
                                  } else {
                                    ToastService.error(
                                      context,
                                      err,
                                      title: 'Submission Failed',
                                      source: 'Attendance',
                                    );
                                  }
                                }
                              },
                        icon: isSubmitting
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(LucideIcons.send, size: 14),
                        label: Text(isSubmitting ? "Submitting..." : "Submit to Admin"),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showHoursBreakdownDialog(
    BuildContext context,
    MonthlySummaryStatsModel? summary,
    WeeklyAnalyticsModel? weekly,
    double targetHours,
    bool isDark,
  ) {
    showDialog(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _kCardBorder.withValues(alpha: 0.6)),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540, maxHeight: 600),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF8B5CF6).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(LucideIcons.clock, color: Color(0xFF8B5CF6), size: 22),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Working Hours & Overtime",
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: _kTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            "Daily Shift Target: ${targetHours.toStringAsFixed(targetHours.truncateToDouble() == targetHours ? 0 : 1)} Hours",
                            style: TextStyle(
                              fontSize: 12,
                              color: _kTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 18),
                      color: _kTextSecondary,
                      splashRadius: 18,
                      onPressed: () => Navigator.of(dialogCtx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Top Metrics Row
                Row(
                  children: [
                    Expanded(
                      child: _buildMetricTile(
                        label: "Daily Average",
                        val: summary?.avgWorkingHoursStr ?? "0h 00m",
                        color: const Color(0xFF8B5CF6),
                        icon: LucideIcons.gauge,
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildMetricTile(
                        label: "Monthly Overtime",
                        val: summary?.overtimeDurationStr ?? "0h 00m",
                        color: const Color(0xFF0EA5E9),
                        icon: LucideIcons.timer,
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                Text(
                  "Recent Days Distribution",
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _kTextPrimary,
                  ),
                ),
                const SizedBox(height: 10),

                Flexible(
                  child: (weekly == null || weekly.days.isEmpty)
                      ? Container(
                          padding: const EdgeInsets.all(28),
                          alignment: Alignment.center,
                          child: Text(
                            "No daily analytics available for this week yet.",
                            style: TextStyle(color: _kTextSecondary, fontSize: 12),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: weekly.days.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final wDay = weekly.days[index];
                            final hours = wDay.workingHours;
                            final targetRatio = (hours / targetHours).clamp(0.0, 1.0);
                            final hasOvertime = wDay.overtimeMinutes > 0;

                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: _kCardBorder.withValues(alpha: 0.5)),
                              ),
                              child: Column(
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        "${wDay.dayName} (${wDay.date})",
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12.5,
                                          color: _kTextPrimary,
                                        ),
                                      ),
                                      Row(
                                        children: [
                                          Text(
                                            "${hours.toStringAsFixed(1)}h",
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                              color: _kTextPrimary,
                                            ),
                                          ),
                                          if (hasOvertime) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: _kSuccess.withValues(alpha: 0.12),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                "+${wDay.overtimeMinutes}m OT",
                                                style: const TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.bold,
                                                  color: _kSuccess,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: targetRatio,
                                      minHeight: 6,
                                      backgroundColor: isDark ? Colors.black26 : Colors.grey.shade200,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        hasOvertime
                                            ? _kSuccess
                                            : (targetRatio >= 1.0 ? const Color(0xFF8B5CF6) : _kWarning),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 20),

                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogCtx).pop(),
                    child: const Text("Close"),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricTile({
    required String label,
    required String val,
    required Color color,
    required IconData icon,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kCardBorder.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 11, color: _kTextSecondary, fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                Text(val, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _kTextPrimary)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaveMetricCol(String label, String val, Color color) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: _kTextSecondary, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 4),
        Text(
          val,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: color),
        ),
      ],
    );
  }

  Widget _buildShiftPolicyCard(BuildContext context) {
    final attendance = ref.watch(attendanceProvider);
    final companySettings = ref.watch(companySettingsProvider);
    final settings = attendance.dashboardData?.officeSettings;

    final start = settings != null && settings.workDayStart.isNotEmpty
        ? settings.workDayStart
        : companySettings.officeWorkingHoursStart;
    final end = settings != null && settings.workDayEnd.isNotEmpty
        ? settings.workDayEnd
        : companySettings.officeWorkingHoursEnd;
    final grace = settings?.lateGraceMinutes ?? companySettings.gracePeriodMins;
    final halfDayH = settings?.halfDayMinimumHours ?? companySettings.halfDayThresholdHours;
    final weekOff = settings != null && settings.weeklyOffDays.isNotEmpty
        ? settings.weeklyOffDays
        : companySettings.weeklyOff;
    final allowWfh = settings?.allowWfh ?? companySettings.allowWfh;

    return _buildCard(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      _kPrimary.withValues(alpha: 0.2),
                      _kPrimary.withValues(alpha: 0.05),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _kPrimary.withValues(alpha: 0.25)),
                ),
                child: const Icon(LucideIcons.shieldCheck, color: _kPrimary, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Shift Schedule & Policy",
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: _kTextPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Admin configured rules for your workplace",
                      style: TextStyle(
                        fontSize: 11,
                        color: _kTextSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _kSuccess.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _kSuccess.withValues(alpha: 0.3)),
                ),
                child: const Text(
                  "Active",
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: _kSuccess,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Compact 2x2 Policy Grid
          LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = constraints.maxWidth > 360
                  ? (constraints.maxWidth - 10) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _buildPolicyChip(
                    width: itemWidth,
                    icon: LucideIcons.clock,
                    iconColor: _kPrimary,
                    title: "Shift Hours",
                    value: "$start – $end",
                    detail: "Target: 8.0h / day",
                  ),
                  _buildPolicyChip(
                    width: itemWidth,
                    icon: LucideIcons.hourglass,
                    iconColor: _kWarning,
                    title: "Grace Period",
                    value: "$grace mins",
                    detail: "Late counted after grace",
                  ),
                  _buildPolicyChip(
                    width: itemWidth,
                    icon: LucideIcons.pieChart,
                    iconColor: const Color(0xFF0EA5E9),
                    title: "Half Day",
                    value: "${halfDayH.toStringAsFixed(1)}h Minimum",
                    detail: "Under min counts Half Day",
                  ),
                  _buildPolicyChip(
                    width: itemWidth,
                    icon: allowWfh ? LucideIcons.home : LucideIcons.calendarOff,
                    iconColor: allowWfh ? const Color(0xFF10B981) : _kHoliday,
                    title: "Off & Remote",
                    value: "$weekOff Off",
                    detail: allowWfh ? "WFH Allowed" : "Office Only",
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),

          // Missed punch hint
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.black.withValues(alpha: 0.2)
                  : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.grey.shade200,
              ),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.lightbulb, size: 14, color: _kWarning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Missed a punch? Click any past date on the calendar to submit Regularization.",
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: _kTextSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    );
  }

  Widget _buildPolicyChip({
    required double width,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String value,
    required String detail,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: width,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A).withValues(alpha: 0.5) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.grey.shade200,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: iconColor, size: 14),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: _kTextSecondary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _kTextPrimary,
                  ),
                ),
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5,
                    color: _kTextSecondary.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyCard(
    BuildContext context,
    String header,
    IconData icon,
    String title,
    String subtitle, {
    VoidCallback? onTap,
    String actionLabel = "View →",
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final kCardBorder = isDark ? const Color(0xFF334155) : Colors.grey.shade300;

    return MouseRegion(
      cursor: onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: onTap,
        child: _buildCard(
          context,
          padding: const EdgeInsets.all(20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF334155).withValues(alpha: 0.4) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: kCardBorder.withValues(alpha: 0.4)),
                ),
                child: Icon(
                  icon,
                  color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            header.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10.5,
                              color: _kTextSecondary,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (onTap != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            actionLabel,
                            style: TextStyle(
                              fontSize: 11,
                              color: _kTextSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        color: _kTextPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: _kTextSecondary,
                        fontWeight: FontWeight.w400,
                        height: 1.35,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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

  // ignore: unused_element
  Widget _buildAnnouncementCard(BuildContext context) {
    final announcementsAsync = ref.watch(announcementsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final kCardBorder = isDark ? const Color(0xFF334155) : Colors.grey.shade300;

    return announcementsAsync.when(
      data: (announcements) {
        if (announcements.isEmpty) {
          return _buildEmptyCard(
            context,
            "Announcements",
            LucideIcons.megaphone,
            "No New Announcements",
            "You're all caught up! Click to view feed.",
            onTap: () => _showAnnouncementsModal(context, announcements),
            actionLabel: "View Feed →",
          );
        }
        final announcement = announcements.first;
        final title = announcement.title;
        final description = announcement.description;

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => _showAnnouncementsModal(context, announcements),
            child: _buildCard(
              context,
              padding: const EdgeInsets.all(20),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF334155).withValues(alpha: 0.4) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kCardBorder.withValues(alpha: 0.4)),
                    ),
                    child: Icon(
                      LucideIcons.megaphone,
                      color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "ANNOUNCEMENTS",
                              style: TextStyle(
                                fontSize: 10.5,
                                color: _kTextSecondary,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                              ),
                            ),
                            Text(
                              "View All (${announcements.length}) →",
                              style: TextStyle(
                                fontSize: 11,
                                color: _kTextSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          title,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                            color: _kTextPrimary,
                            letterSpacing: -0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          description,
                          style: TextStyle(
                            fontSize: 12,
                            color: _kTextSecondary,
                            fontWeight: FontWeight.w400,
                            height: 1.35,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => _buildEmptyCard(
        context,
        "Announcements",
        LucideIcons.megaphone,
        "Unable to Load",
        "Click to retry loading announcements.",
        onTap: () => ref.refresh(announcementsProvider),
        actionLabel: "Retry ↻",
      ),
    );
  }

  // ── Compact Minimal Chips (Holidays + Announcements) — no color, blue underline on hover ──
  Widget _buildQuickAccessChips(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final holidaysAsync = ref.watch(holidaysProvider);
    final announcementsAsync = ref.watch(announcementsProvider);

    final holidayCount = holidaysAsync.maybeWhen(
      data: (list) => list.length,
      orElse: () => 0,
    );
    final announcementCount = announcementsAsync.maybeWhen(
      data: (list) => list.length,
      orElse: () => 0,
    );

    void onHolidayTap() {
      _showHolidaysModal(context, holidaysAsync.asData?.value);
    }

    void onAnnouncementTap() {
      _showAnnouncementsModal(context, announcementsAsync.asData?.value);
    }

    return Row(
      children: [
        Expanded(
          child: _QuickChip(
            icon: LucideIcons.calendarDays,
            label: 'Upcoming Holidays',
            count: holidayCount,
            isLoading: holidaysAsync.isLoading,
            onTap: onHolidayTap,
            isDark: isDark,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: _QuickChip(
            icon: LucideIcons.megaphone,
            label: 'Announcements',
            count: announcementCount,
            isLoading: announcementsAsync.isLoading,
            onTap: onAnnouncementTap,
            isDark: isDark,
          ),
        ),
      ],
    );
  }

  // ignore: unused_element
  Widget _buildUpcomingHolidaysCard(BuildContext context) {
    final holidaysAsync = ref.watch(holidaysProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final kCardBorder = isDark ? const Color(0xFF334155) : Colors.grey.shade300;

    return holidaysAsync.when(
      data: (holidays) {
        if (holidays.isEmpty) {
          return _buildEmptyCard(
            context,
            "Upcoming Holidays",
            LucideIcons.calendarDays,
            "No Upcoming Holidays",
            "Click to view full annual holiday calendar.",
            onTap: () => _showHolidaysModal(context, holidays),
            actionLabel: "View Calendar →",
          );
        }
        final holiday = holidays.first;
        final name = holiday.name;
        final type = holiday.type;
        final dateObj = holiday.date;

        final monthStr = [
          'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
          'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
        ][dateObj.month - 1];
        final dayStr = [
          'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'
        ][dateObj.weekday - 1];
        final formattedDate = "$monthStr ${dateObj.day} • $dayStr • $type";

        final daysUntil = dateObj.difference(DateTime.now()).inDays;
        final countdownLabel = daysUntil == 0
            ? "Today"
            : (daysUntil == 1 ? "Tomorrow" : "In $daysUntil days");

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => _showHolidaysModal(context, holidays),
            child: _buildCard(
              context,
              padding: const EdgeInsets.all(20),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF334155).withValues(alpha: 0.4) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kCardBorder.withValues(alpha: 0.4)),
                    ),
                    child: Icon(
                      LucideIcons.calendarDays,
                      color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "UPCOMING HOLIDAYS",
                              style: TextStyle(
                                fontSize: 10.5,
                                color: _kTextSecondary,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                countdownLabel,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: _kTextPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          name,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                            color: _kTextPrimary,
                            letterSpacing: -0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          formattedDate,
                          style: TextStyle(
                            fontSize: 12,
                            color: _kTextSecondary,
                            fontWeight: FontWeight.w400,
                            height: 1.35,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => _buildEmptyCard(
        context,
        "Upcoming Holidays",
        LucideIcons.calendarDays,
        "Unable to Load",
        "Click to retry loading holidays.",
        onTap: () => ref.refresh(holidaysProvider),
        actionLabel: "Retry ↻",
      ),
    );
  }

  void _showHolidaysModal(BuildContext context, [List<Holiday>? initialHolidays]) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final kCard = isDark ? const Color(0xFF1E293B) : AppColors.cardLight;
    final kCardBorder = isDark ? const Color(0xFF334155) : Colors.grey.shade300;
    final kTextPrimary = isDark ? Colors.white : AppColors.textPrimaryLight;
    final kTextSecondary = isDark ? const Color(0xFF94A3B8) : AppColors.textSecondaryLight;

    showDialog(
      context: context,
      builder: (ctx) => Consumer(
        builder: (context, ref, _) {
          final holidays = ref.watch(holidaysProvider).asData?.value ?? initialHolidays ?? [];
          return Dialog(
            backgroundColor: kCard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: kCardBorder.withValues(alpha: 0.5)),
            ),
            insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560, maxHeight: 600),
              child: Padding(
                padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF334155).withValues(alpha: 0.5) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: kCardBorder.withValues(alpha: 0.5)),
                      ),
                      child: Icon(
                        LucideIcons.calendarDays,
                        color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Annual Holiday Calendar',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: kTextPrimary,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${holidays.length} holidays scheduled for ${DateTime.now().year}',
                            style: TextStyle(fontSize: 12, color: kTextSecondary, fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(LucideIcons.x, size: 18, color: kTextSecondary),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (holidays.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(LucideIcons.calendarOff, size: 36, color: kTextSecondary.withValues(alpha: 0.5)),
                          const SizedBox(height: 10),
                          Text('No upcoming holidays scheduled', style: TextStyle(color: kTextSecondary, fontSize: 13)),
                        ],
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: holidays.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, idx) {
                        final h = holidays[idx];
                        final isUpcoming = h.date.isAfter(DateTime.now().subtract(const Duration(days: 1)));
                        final daysUntil = h.date.difference(DateTime.now()).inDays;
                        final dateStr = DateFormat('dd MMM yyyy, EEEE').format(h.date);

                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.grey.shade200,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF334155).withValues(alpha: 0.4) : Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: kCardBorder.withValues(alpha: 0.4)),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      DateFormat('MMM').format(h.date).toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: kTextSecondary,
                                      ),
                                    ),
                                    Text(
                                      '${h.date.day}',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w900,
                                        color: kTextPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      h.name,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: kTextPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '$dateStr • ${h.type}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: kTextSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isUpcoming && daysUntil >= 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: isDark ? Colors.white.withValues(alpha: 0.07) : Colors.grey.shade200,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    daysUntil == 0
                                        ? "Today"
                                        : (daysUntil == 1 ? "Tomorrow" : "In $daysUntil d"),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: kTextPrimary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text('Close', style: TextStyle(color: kTextSecondary, fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  ),
);
}

  void _showAnnouncementsModal(BuildContext context, [List<Announcement>? initialAnnouncements]) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final kCard = isDark ? const Color(0xFF1E293B) : AppColors.cardLight;
    final kCardBorder = isDark ? const Color(0xFF334155) : Colors.grey.shade300;
    final kTextPrimary = isDark ? Colors.white : AppColors.textPrimaryLight;
    final kTextSecondary = isDark ? const Color(0xFF94A3B8) : AppColors.textSecondaryLight;

    showDialog(
      context: context,
      builder: (ctx) => Consumer(
        builder: (context, ref, _) {
          final announcements = ref.watch(announcementsProvider).asData?.value ?? initialAnnouncements ?? [];
          return Dialog(
            backgroundColor: kCard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: kCardBorder.withValues(alpha: 0.5)),
            ),
            insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560, maxHeight: 600),
              child: Padding(
                padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF334155).withValues(alpha: 0.5) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: kCardBorder.withValues(alpha: 0.5)),
                      ),
                      child: Icon(
                        LucideIcons.megaphone,
                        color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Company Announcements',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: kTextPrimary,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${announcements.length} official notices & updates',
                            style: TextStyle(fontSize: 12, color: kTextSecondary, fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(LucideIcons.x, size: 18, color: kTextSecondary),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (announcements.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(LucideIcons.bell, size: 36, color: kTextSecondary.withValues(alpha: 0.5)),
                          const SizedBox(height: 10),
                          Text('No announcements available', style: TextStyle(color: kTextSecondary, fontSize: 13)),
                        ],
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: announcements.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, idx) {
                        final a = announcements[idx];
                        final dateStr = a.timestamp.toString().split(' ')[0];

                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.grey.shade200,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      a.title,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: kTextPrimary,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    dateStr,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: kTextSecondary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                a.description,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: kTextSecondary,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text('Close', style: TextStyle(color: kTextSecondary, fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  ),
);
}
}

// ─── Live Calendar & Inspector Widget ─────────────────────────────────────────
class LiveCalendar extends ConsumerStatefulWidget {
  final bool isDark;

  const LiveCalendar({super.key, required this.isDark});

  @override
  ConsumerState<LiveCalendar> createState() => _LiveCalendarState();
}

class _LiveCalendarState extends ConsumerState<LiveCalendar>
    with SingleTickerProviderStateMixin {
  late DateTime _selectedDate;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  Timer? _midnightTimer;

  TimeOfDay? _customPunchIn;
  TimeOfDay? _customPunchOut;
  final TextEditingController _reasonController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _startMidnightTimer();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  void _startMidnightTimer() {
    _midnightTimer = Timer.periodic(const Duration(seconds: 15), (timer) {
      final now = DateTime.now();
      if (now.day != _selectedDate.day) {
        if (mounted) {
          setState(() {
            _selectedDate = now;
          });
          ref.read(attendanceProvider.notifier).refreshDashboard();
        }
      } else {
        // Auto-sync dashboard to reflect Admin approvals dynamically
        if (mounted) {
          ref.read(attendanceProvider.notifier).refreshDashboard();
        }
      }
    });
  }

  TimeOfDay? _parseTimeString(String? timeStr) {
    if (timeStr == null || timeStr.trim().isEmpty || timeStr == '--:--') return null;
    final clean = timeStr.trim().toUpperCase();
    final match = RegExp(r'^(\d{1,2}):(\d{2})(?:\s*([AP]M))?$').firstMatch(clean);
    if (match != null) {
      int h = int.parse(match.group(1)!);
      final m = int.parse(match.group(2)!);
      final ampm = match.group(3);
      if (ampm == 'PM' && h < 12) h += 12;
      if (ampm == 'AM' && h == 12) h = 0;
      return TimeOfDay(hour: h, minute: m);
    }
    return null;
  }

  String _formatTimeOfDay(TimeOfDay tod) {
    final now = DateTime.now();
    final dt = DateTime(now.year, now.month, now.day, tod.hour, tod.minute);
    return DateFormat('hh:mm a').format(dt);
  }

  Future<void> _pickPunchInTime(BuildContext context, String currentCheckIn) async {
    final initial = _customPunchIn ?? _parseTimeString(currentCheckIn) ?? const TimeOfDay(hour: 9, minute: 30);
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: "SELECT CLOCK IN TIME",
    );
    if (picked != null) {
      setState(() {
        _customPunchIn = picked;
      });
    }
  }

  Future<void> _pickPunchOutTime(BuildContext context, String currentCheckOut) async {
    final initial = _customPunchOut ?? _parseTimeString(currentCheckOut) ?? const TimeOfDay(hour: 18, minute: 30);
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: "SELECT CLOCK OUT TIME",
    );
    if (picked != null) {
      setState(() {
        _customPunchOut = picked;
      });
    }
  }

  OverlayEntry? _hoverEntry;
  DateTime? _hoveringDate;

  void _removeHover() {
    _hoverEntry?.remove();
    _hoverEntry = null;
    _hoveringDate = null;
  }

  void _onCellHover(BuildContext context, LayerLink link, String message, DateTime date) {
    if (_hoveringDate == date) return;
    _removeHover();
    _hoveringDate = date;

    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    final isDark = widget.isDark;

    final renderBox = context.findRenderObject() as RenderBox?;
    final cellPos = renderBox != null && renderBox.hasSize
        ? renderBox.localToGlobal(Offset.zero)
        : null;

    final mediaQuery = MediaQuery.maybeOf(context);
    final screenWidth = mediaQuery?.size.width ?? 1200.0;
    const tooltipWidth = 260.0;
    const cellWidth = 36.0;

    double offsetDx = -(tooltipWidth - cellWidth) / 2;
    if (cellPos != null) {
      final globalLeft = cellPos.dx + offsetDx;
      if (globalLeft < 16.0) {
        offsetDx += (16.0 - globalLeft);
      } else {
        final globalRight = cellPos.dx + offsetDx + tooltipWidth;
        if (globalRight > screenWidth - 16.0) {
          offsetDx -= (globalRight - (screenWidth - 16.0));
        }
      }
    } else {
      final colIndex = date.weekday % 7;
      if (colIndex <= 1) {
        offsetDx = -10.0;
      } else if (colIndex >= 5) {
        offsetDx = -(tooltipWidth - cellWidth);
      }
    }

    final isNearTop = cellPos != null ? cellPos.dy < 220.0 : (date.day <= 7);
    final offsetDy = isNearTop ? 44.0 : -124.0;

    _hoverEntry = OverlayEntry(
      builder: (ctx) => Positioned(
        width: tooltipWidth,
        child: CompositedTransformFollower(
          link: link,
          showWhenUnlinked: false,
          offset: Offset(offsetDx, offsetDy),
          child: IgnorePointer(
            ignoring: true,
            child: Material(
              color: Colors.transparent,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.10),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: Text(
                  message,
                  style: TextStyle(
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.45,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    overlay.insert(_hoverEntry!);
  }

  void _changeMonth(DateTime newMonth) {
    _removeHover();
    setState(() {
      final now = DateTime.now();
      if (newMonth.year == now.year && newMonth.month == now.month) {
        _selectedDate = now;
      } else {
        _selectedDate = DateTime(newMonth.year, newMonth.month, 1);
      }
      _customPunchIn = null;
      _customPunchOut = null;
    });
    ref.read(attendanceProvider.notifier).setMonth(newMonth);
  }

  void _showMonthPickerModal(BuildContext context, DateTime currentMonth) {
    int pickerYear = currentMonth.year;
    final months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final isDark = widget.isDark;
          return AlertDialog(
            backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  "Select Month",
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(LucideIcons.chevronLeft, size: 16),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        setDlgState(() {
                          pickerYear--;
                        });
                      },
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _kPrimary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        "$pickerYear",
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _kPrimary),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.chevronRight, size: 16),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        setDlgState(() {
                          pickerYear++;
                        });
                      },
                    ),
                  ],
                ),
              ],
            ),
            content: SizedBox(
              width: 320,
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 2.2,
                ),
                itemCount: 12,
                itemBuilder: (context, idx) {
                  final mIdx = idx + 1;
                  final isCurrentSelection = currentMonth.year == pickerYear && currentMonth.month == mIdx;
                  return InkWell(
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _changeMonth(DateTime(pickerYear, mIdx, 1));
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isCurrentSelection
                            ? _kPrimary
                            : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.shade100),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isCurrentSelection
                              ? _kPrimary
                              : (isDark ? Colors.white12 : Colors.grey.shade300),
                        ),
                      ),
                      child: Text(
                        months[idx],
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: isCurrentSelection ? FontWeight.w800 : FontWeight.w600,
                          color: isCurrentSelection
                              ? Colors.white
                              : (isDark ? Colors.white : const Color(0xFF1E293B)),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text("Cancel"),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _removeHover();
    _midnightTimer?.cancel();
    _pulseController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final attendance = ref.watch(attendanceProvider);
    final calendarDays = attendance.dashboardData?.calendarDays ?? [];
    final selectedMonth = attendance.selectedMonth;

    final kTextPrimary = widget.isDark ? Colors.white : AppColors.textPrimaryLight;
    final kTextSecondary = widget.isDark
        ? const Color(0xFF94A3B8)
        : AppColors.textSecondaryLight;

    final isSidebarOpen = !ref.watch(employeeUiProvider).collapsedSidebar;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── 1. Top Hub Header & Compact Month Selector ──────────────────────
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: widget.isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
                border: Border.all(
                  color: widget.isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : const Color(0xFFCBD5E1),
                  width: 1.2,
                ),
              ),
              child: Icon(
                LucideIcons.calendarDays,
                color: widget.isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                size: 16,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: isSidebarOpen
                  ? Text(
                      "Attendance Calendar",
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: kTextPrimary,
                        letterSpacing: -0.3,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Attendance Calendar",
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: kTextPrimary,
                            letterSpacing: -0.3,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          "View shifts, punches & daily status",
                          style: TextStyle(
                            fontSize: 11.5,
                            color: kTextSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
            ),
            const SizedBox(width: 8),
            // Month navigation controls
            Row(
              children: [
                // Unified Capsule: < Month Year >
                Container(
                  height: 36,
                  decoration: BoxDecoration(
                    color: widget.isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(
                      color: widget.isDark
                          ? Colors.white.withValues(alpha: 0.10)
                          : const Color(0xFFCBD5E1),
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Prev Month Button
                      InkWell(
                        onTap: () {
                          final prevMonth = DateTime(
                            selectedMonth.year,
                            selectedMonth.month - 1,
                            1,
                          );
                          _changeMonth(prevMonth);
                        },
                        borderRadius: const BorderRadius.horizontal(left: Radius.circular(100)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Icon(
                            LucideIcons.chevronLeft,
                            size: 15,
                            color: widget.isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                      // Month Text (No down arrow)
                      InkWell(
                        onTap: () => _showMonthPickerModal(context, selectedMonth),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            DateFormat('MMM yyyy').format(selectedMonth),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: widget.isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                      ),
                      // Next Month Button
                      InkWell(
                        onTap: () {
                          final nextMonth = DateTime(
                            selectedMonth.year,
                            selectedMonth.month + 1,
                            1,
                          );
                          _changeMonth(nextMonth);
                        },
                        borderRadius: const BorderRadius.horizontal(right: Radius.circular(100)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Icon(
                            LucideIcons.chevronRight,
                            size: 15,
                            color: widget.isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Circular Pill Today Button
                InkWell(
                  onTap: () {
                    final now = DateTime.now();
                    _changeMonth(now);
                  },
                  borderRadius: BorderRadius.circular(100),
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 13),
                    decoration: BoxDecoration(
                      color: widget.isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(
                        color: widget.isDark
                            ? Colors.white.withValues(alpha: 0.10)
                            : const Color(0xFFCBD5E1),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.calendarCheck,
                          size: 14,
                          color: widget.isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          "Today",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: widget.isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Circular Refresh Button
                InkWell(
                  onTap: () {
                    ref.read(attendanceProvider.notifier).refreshDashboard();
                  },
                  borderRadius: BorderRadius.circular(100),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: widget.isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : const Color(0xFFF8FAFC),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: widget.isDark
                            ? Colors.white.withValues(alpha: 0.10)
                            : const Color(0xFFCBD5E1),
                        width: 1.2,
                      ),
                    ),
                    child: Icon(
                      LucideIcons.refreshCw,
                      size: 13,
                      color: widget.isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),

        // ── 2. Compact Calendar Grid ─────────────────────────────────────────
        _buildCalendarGrid(context, attendance, calendarDays),
        const SizedBox(height: 20),

        // ── 3. Selected Day Details & Regularization Request Card ────────────
        _buildSelectedDayRequestCard(context, attendance, calendarDays),
      ],
    );
  }

  Widget _buildCalendarGrid(
    BuildContext context,
    AttendanceState attendance,
    List<CalendarDayDataModel> calendarDays,
  ) {
    final kTextSecondary = widget.isDark
        ? const Color(0xFF94A3B8)
        : AppColors.textSecondaryLight;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            TableCalendar(
              firstDay: DateTime.utc(2020, 1, 1),
              lastDay: DateTime.utc(2030, 12, 31),
              focusedDay: attendance.selectedMonth,
              currentDay: DateTime.now(),
              calendarFormat: CalendarFormat.month,
          availableGestures: AvailableGestures.none,
              headerVisible: false,
              rowHeight: 44,
              daysOfWeekHeight: 28,
              onPageChanged: (focusedDay) {
                ref.read(attendanceProvider.notifier).setMonth(focusedDay);
              },
              daysOfWeekStyle: DaysOfWeekStyle(
                weekdayStyle: TextStyle(
                  color: kTextSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
                weekendStyle: const TextStyle(
                  color: _kHoliday,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              calendarStyle: const CalendarStyle(outsideDaysVisible: false),
              calendarBuilders: CalendarBuilders(
                defaultBuilder: (context, date, _) => _buildDayTile(date, calendarDays, attendance),
                todayBuilder: (context, date, _) => _buildDayTile(date, calendarDays, attendance),
                selectedBuilder: (context, date, _) => _buildDayTile(date, calendarDays, attendance),
                disabledBuilder: (context, date, _) => const SizedBox(),
                outsideBuilder: (context, date, _) => const SizedBox(),
              ),
            ),
            const SizedBox(height: 16),
            // Compact Status Legend with Pending Indicator
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                _buildLegendPill(_kSuccess, "Present"),
                _buildLegendPill(_kWarning, "Late"),
                _buildLegendPill(const Color(0xFFF97316), "Half Day"),
                _buildLegendPill(_kDanger, "Absent"),
                _buildLegendPill(_kLeave, "Leave"),
                _buildLegendPill(_kHoliday, "Holiday/Off"),
                _buildLegendPill(const Color(0xFFF59E0B), "⏳ Pending Request", isPendingStyle: true),
                _buildLegendPill(_kPrimary, "Today"),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendPill(Color color, String text, {bool isPendingStyle = false}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: isPendingStyle ? Colors.transparent : color,
            shape: BoxShape.circle,
            border: isPendingStyle
                ? Border.all(color: color, width: 2)
                : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          text,
          style: TextStyle(
            fontSize: 11,
            color: widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildDayTile(
    DateTime date,
    List<CalendarDayDataModel> calendarDays,
    AttendanceState attendance,
  ) {
    final day = date.day;
    final dateStr = DateFormat('yyyy-MM-dd').format(date);
    CalendarDayDataModel? dayData;
    try {
      dayData = calendarDays.firstWhere((cd) => cd.day == day && cd.date == dateStr);
    } catch (_) {}

    final isToday = isSameDay(date, DateTime.now());
    final isSelected = isSameDay(date, _selectedDate);
    final isFuture = dayData?.isFuture ?? (date.isAfter(DateTime.now()) && !isToday);

    // Check if this date has a pending regularization request
    final pendingCorrection = attendance.corrections.where((c) {
      final cDate = c.attendanceDate.split('T').first;
      return cDate == dateStr && c.status.toUpperCase() == 'PENDING';
    }).firstOrNull;

    Color badgeColor = widget.isDark ? const Color(0xFF334155) : Colors.grey.shade300;
    Color tileBgColor = Colors.transparent;

    if (dayData != null) {
      if (dayData.status == 'Present' ||
          dayData.status == 'Worked on Week Off' ||
          dayData.status == 'Worked on Holiday') {
        badgeColor = _kSuccess;
        tileBgColor = _kSuccess.withValues(alpha: 0.08);
      } else if (dayData.status == 'Late') {
        badgeColor = _kWarning;
        tileBgColor = _kWarning.withValues(alpha: 0.10);
      } else if (dayData.status == 'Half Day') {
        badgeColor = const Color(0xFFF97316);
        tileBgColor = const Color(0xFFF97316).withValues(alpha: 0.10);
      } else if (dayData.status == 'Leave') {
        badgeColor = _kLeave;
        tileBgColor = _kLeave.withValues(alpha: 0.10);
      } else if (dayData.status == 'Holiday') {
        badgeColor = _kHoliday;
        tileBgColor = _kHoliday.withValues(alpha: 0.08);
      } else if (dayData.status == 'Week Off') {
        badgeColor = _kHoliday;
        tileBgColor = _kHoliday.withValues(alpha: 0.06);
      } else if (dayData.status == 'Not Joined' || dayData.status == 'Future') {
        badgeColor = Colors.transparent;
        tileBgColor = Colors.transparent;
      } else if (dayData.status == 'Absent' || (!isFuture && !isToday)) {
        badgeColor = _kDanger;
        tileBgColor = _kDanger.withValues(alpha: 0.08);
      }
    } else if (isFuture) {
      tileBgColor = Colors.transparent;
      badgeColor = Colors.transparent;
    }

    // Pending override styling: subtle warm amber glow & amber border
    final isPending = pendingCorrection != null;
    if (isPending) {
      tileBgColor = const Color(0xFFF59E0B).withValues(alpha: 0.14);
      badgeColor = const Color(0xFFF59E0B);
    }

    // Tooltip text for desktop hover
    String tooltipMessage = "";
    if (isPending) {
      final subDateStr = pendingCorrection.createdAt.isNotEmpty
          ? DateFormat('dd MMM').format(DateTime.tryParse(pendingCorrection.createdAt) ?? date)
          : DateFormat('dd MMM').format(date);
      tooltipMessage = "📅 ${DateFormat('EEE, dd MMM yyyy').format(date)}\n"
          "⏳ Regularization Pending with Admin (Submitted: $subDateStr)\n"
          "Requested: ${pendingCorrection.requestedPunchIn ?? '--'} – ${pendingCorrection.requestedPunchOut ?? '--'}\n"
          "Reason: \"${pendingCorrection.reason}\"";
    } else if (dayData != null) {
      tooltipMessage = "📅 ${DateFormat('EEE, dd MMM yyyy').format(date)}\n"
          "${dayData.status} · ${dayData.workMode}\n"
          "Clock In: ${dayData.checkIn}   |   Clock Out: ${dayData.checkOut}\n"
          "Worked: ${dayData.workingHoursStr}";
      if (dayData.lateMinutes > 0) {
        tooltipMessage += "\n⚠️ Late arrival: ${dayData.lateMinutes} mins";
      }
      if (dayData.overtimeMinutes > 0) {
        tooltipMessage += "\n⚡ Overtime: +${dayData.overtimeMinutes} mins";
      }
    } else if (isFuture) {
      tooltipMessage = "📅 ${DateFormat('EEEE, MMM d').format(date)}\nUpcoming scheduled day";
    } else if (isToday) {
      tooltipMessage = "📅 ${DateFormat('EEEE, MMM d').format(date)}\nToday's live attendance session";
    } else {
      tooltipMessage = "📅 ${DateFormat('EEEE, MMM d').format(date)}\nAbsent · Missed Punch";
    }

    // Equal width and height (symmetric 36x36 rounded tile)
    Widget cellContent = Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isSelected
            ? (widget.isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.grey.shade200)
            : tileBgColor,
        borderRadius: BorderRadius.circular(10),
        border: isPending
            ? Border.all(color: const Color(0xFFF59E0B), width: 1.5)
            : Border.all(
                color: badgeColor != Colors.transparent
                    ? badgeColor.withValues(alpha: 0.22)
                    : (widget.isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : Colors.grey.shade200),
              ),
        boxShadow: isPending
            ? [
                BoxShadow(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                  blurRadius: 6,
                )
              ]
            : null,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            "$day",
            style: TextStyle(
              fontWeight: isSelected || isToday || isPending ? FontWeight.w900 : FontWeight.w700,
              fontSize: 12.5,
              color: isPending
                  ? const Color(0xFFD97706)
                  : (isToday
                      ? _kPrimary
                      : (isFuture
                          ? (widget.isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8))
                          : (widget.isDark ? Colors.white : const Color(0xFF0F172A)))),
            ),
          ),
          const SizedBox(height: 2),
          if (isPending)
            // Micro Pending Indicator
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(3),
              ),
              child: const Icon(LucideIcons.hourglass, size: 7, color: Color(0xFFD97706)),
            )
          else if (badgeColor != Colors.transparent && !isFuture)
            // Micro Status Dot
            Container(
              width: 4.5,
              height: 4.5,
              decoration: BoxDecoration(
                color: badgeColor,
                shape: BoxShape.circle,
              ),
            )
          else if (isToday)
            Container(
              width: 4.5,
              height: 4.5,
              decoration: const BoxDecoration(
                color: _kPrimary,
                shape: BoxShape.circle,
              ),
            )
          else
            const SizedBox(height: 4.5),
        ],
      ),
    );

    if (isToday) {
      cellContent = AnimatedBuilder(
        animation: _pulseAnimation,
        builder: (context, child) {
          return Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: _kPrimary.withValues(alpha: 0.25 * _pulseAnimation.value),
                  blurRadius: 6 * _pulseAnimation.value,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: child,
          );
        },
        child: cellContent,
      );
    }

    final link = LayerLink();

    Widget tileWidget = CompositedTransformTarget(
      link: link,
      child: Center(
        child: InkWell(
          onTap: () {
            _removeHover();
            setState(() {
              _selectedDate = date;
              _customPunchIn = null;
              _customPunchOut = null;
            });
          },
          borderRadius: BorderRadius.circular(10),
          child: cellContent,
        ),
      ),
    );

    return MouseRegion(
      onEnter: (_) => _onCellHover(context, link, tooltipMessage, date),
      onExit: (_) {
        if (_hoveringDate == date) {
          _removeHover();
        }
      },
      child: tileWidget,
    );
  }

  // ── 3. Selected Day Details & Regularization Request Card ──────────────────
  // ─── 2. Selected Day Detail & Request Card (Below Calendar) ───────────
  Widget _buildSelectedDayRequestCard(
    BuildContext context,
    AttendanceState attendance,
    List<CalendarDayDataModel> calendarDays,
  ) {
    final isDark = widget.isDark;
    final kTextPrimary = isDark ? Colors.white : AppColors.textPrimaryLight;
    final kTextSecondary = isDark
        ? const Color(0xFF94A3B8)
        : AppColors.textSecondaryLight;

    final date = _selectedDate;
    final dateStr = DateFormat('yyyy-MM-dd').format(date);
    final isToday = isSameDay(date, DateTime.now());
    final isFuture = date.isAfter(DateTime.now()) && !isToday;

    // Day Data
    final dayData = calendarDays.cast<CalendarDayDataModel?>().firstWhere(
          (d) => d != null && d.date == dateStr,
          orElse: () => null,
        );

    final status = isToday
        ? 'Today'
        : (dayData?.status ?? (isFuture ? 'Upcoming' : 'Absent'));
    final statusColor = _getStatusColor(status);

    // Pending regularization check
    final pendingCorrection = attendance.corrections
        .cast<AttendanceCorrectionModel?>()
        .firstWhere(
          (c) =>
              c != null &&
              c.attendanceDate == dateStr &&
              c.status.toUpperCase() == 'PENDING',
          orElse: () => null,
        );

    final checkIn = dayData?.checkIn ?? '--:--';
    final checkOut = dayData?.checkOut ?? '--:--';
    final displayCheckIn = _customPunchIn != null ? _formatTimeOfDay(_customPunchIn!) : checkIn;
    final displayCheckOut = _customPunchOut != null ? _formatTimeOfDay(_customPunchOut!) : checkOut;
    final workingStr = dayData?.workingHoursStr ?? '--h --m';

    final dateFormatted = DateFormat('EEEE, MMMM d, yyyy').format(date);
    final canRegularize = pendingCorrection == null && !isFuture && status != 'Not Joined';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A).withValues(alpha: 0.6) : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.grey.shade200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row: Selected Date + Status Chip
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: _kPrimary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const Icon(LucideIcons.calendarCheck, size: 15, color: _kPrimary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dateFormatted,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: kTextPrimary,
                      ),
                    ),
                    Text(
                      isToday
                          ? "Today's live attendance session"
                          : (isFuture ? "Upcoming scheduled day" : "Selected day punch record"),
                      style: TextStyle(
                        fontSize: 10.5,
                        color: kTextSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: statusColor.withValues(alpha: 0.35)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_getStatusIcon(status), size: 11, color: statusColor),
                    const SizedBox(width: 4),
                    Text(
                      status,
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: statusColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Punch Times & Tracked Hours
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _buildPunchTile(
                    title: "Clock In",
                    time: displayCheckIn,
                    icon: LucideIcons.logIn,
                    color: _kSuccess,
                    isDark: isDark,
                    isClickable: true,
                    subtitle: "Tap to pick 🕒",
                    onTap: () => _pickPunchInTime(context, checkIn),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildPunchTile(
                    title: "Clock Out",
                    time: displayCheckOut,
                    icon: LucideIcons.logOut,
                    color: const Color(0xFF0EA5E9),
                    isDark: isDark,
                    isClickable: true,
                    subtitle: "Tap to pick 🕒",
                    onTap: () => _pickPunchOutTime(context, checkOut),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildPunchTile(
                    title: "Worked Hours",
                    time: workingStr,
                    icon: LucideIcons.clock,
                    color: _kPrimary,
                    isDark: isDark,
                    isClickable: false,
                    subtitle: "Auto Tracked",
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Meta Badges
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: [
              if ((dayData?.lateMinutes ?? 0) > 0)
                _buildMetaPill(
                  icon: LucideIcons.triangleAlert,
                  text: "${dayData!.lateMinutes}m Late",
                  isDark: isDark,
                  color: _kDanger,
                ),
              if ((dayData?.overtimeMinutes ?? 0) > 0)
                _buildMetaPill(
                  icon: LucideIcons.zap,
                  text: "+${dayData!.overtimeMinutes}m OT",
                  isDark: isDark,
                  color: _kSuccess,
                ),
              if (dayData?.workMode != null && dayData!.workMode.isNotEmpty)
                _buildMetaPill(
                  icon: LucideIcons.building2,
                  text: dayData.workMode,
                  isDark: isDark,
                  color: const Color(0xFF8B5CF6),
                ),

            ],
          ),
          const SizedBox(height: 10),

          // ── Regularization Request Area (Inline, No Popup) ──
          if (pendingCorrection != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.clock, size: 14, color: Color(0xFFD97706)),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      "Pending Approval: ${pendingCorrection.requestedPunchIn ?? '--'} - ${pendingCorrection.requestedPunchOut ?? '--'}"
                      " (${pendingCorrection.reason})",
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFD97706),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ] else if (canRegularize) ...[
            // Reason text field
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(9),
              ),
              child: TextField(
                controller: _reasonController,
                minLines: 1,
                maxLines: 2,
                cursorColor: _kPrimary,
                textAlignVertical: TextAlignVertical.center,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
                decoration: InputDecoration(
                  hintText: 'Reason for regularization (required)...',
                  hintStyle: TextStyle(
                    fontSize: 11.5,
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF94A3B8),
                  ),
                  prefixIcon: const Padding(
                    padding: EdgeInsets.only(left: 10, right: 8),
                    child: Icon(LucideIcons.messageSquare, size: 14, color: _kPrimary),
                  ),
                  prefixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                ),
              ),
            ),
            const SizedBox(height: 7),
            // Send Request button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kPrimary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(LucideIcons.send, size: 13),
                label: Text(
                  _isSubmitting ? "Submitting..." : "Send Request",
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
                onPressed: _isSubmitting
                    ? null
                    : () async {
                        final reason = _reasonController.text.trim();
                        if (reason.isEmpty) {
                          ToastService.warning(
                            context,
                            'Please enter a reason for the request.',
                            title: 'Missing Reason',
                            source: 'Attendance',
                          );
                          return;
                        }
                        setState(() => _isSubmitting = true);
                        final error = await ref
                            .read(attendanceProvider.notifier)
                            .submitRegularization(
                              attendanceDate: dateStr,
                              requestedPunchIn: displayCheckIn != '--:--' ? displayCheckIn : null,
                              requestedPunchOut: displayCheckOut != '--:--' ? displayCheckOut : null,
                              reason: reason,
                            );
                        if (mounted) {
                          setState(() {
                            _isSubmitting = false;
                            if (error == null) {
                              _reasonController.clear();
                              _customPunchIn = null;
                              _customPunchOut = null;
                            }
                          });
                          if (context.mounted) {
                            if (error == null) {
                              ToastService.success(
                                context,
                                'Regularization request submitted for Admin review.',
                                title: 'Submitted',
                                source: 'Attendance',
                              );
                            } else {
                              ToastService.error(
                                context,
                                error,
                                title: 'Request Failed',
                                source: 'Attendance',
                              );
                            }
                          }
                        }
                      },
              ),
            ),
          ] else ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.info, size: 13, color: kTextSecondary),
                  const SizedBox(width: 6),
                  Text(
                    isFuture
                        ? "Scheduled upcoming day. No punch adjustment required."
                        : "No punch adjustment available for this day.",
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: kTextSecondary),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }


  Widget _buildPunchTile({
    required String title,
    required String time,
    required IconData icon,
    required Color color,
    required bool isDark,
    bool isClickable = false,
    String? subtitle,
    VoidCallback? onTap,
  }) {
    final subText = subtitle ?? (isClickable ? "Tap to pick 🕒" : "Tracked total ⏱️");

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isClickable)
                Icon(LucideIcons.clock, size: 10, color: color.withValues(alpha: 0.8)),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            time,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subText,
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w600,
              color: isClickable
                  ? color.withValues(alpha: 0.9)
                  : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
            ),
          ),
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isClickable
              ? color.withValues(alpha: 0.35)
              : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.shade200),
        ),
      ),
      child: onTap != null
          ? Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(10),
                child: content,
              ),
            )
          : content,
    );
  }

  Widget _buildMetaPill({
    required IconData icon,
    required String text,
    required bool isDark,
    Color? color,
  }) {
    final effColor = color ?? (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: effColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: effColor),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: effColor,
            ),
          ),
        ],
      ),
    );
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'Present':
      case 'Worked on Week Off':
      case 'Worked on Holiday':
        return LucideIcons.checkCircle2;
      case 'Late':
        return LucideIcons.clockAlert;
      case 'Half Day':
        return LucideIcons.pieChart;
      case 'Leave':
        return LucideIcons.fileText;
      case 'Holiday':
        return LucideIcons.sun;
      case 'Week Off':
        return LucideIcons.calendarOff;
      case 'Upcoming':
        return LucideIcons.calendar;
      case 'Not Joined':
        return LucideIcons.userPlus;
      case 'Today':
        return LucideIcons.calendarCheck;
      default:
        return LucideIcons.xCircle;
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Present':
      case 'Worked on Week Off':
      case 'Worked on Holiday':
        return _kSuccess;
      case 'Late':
        return _kWarning;
      case 'Half Day':
        return const Color(0xFFF97316);
      case 'Leave':
        return _kLeave;
      case 'Holiday':
      case 'Week Off':
      case 'Not Joined':
        return _kHoliday;
      case 'Upcoming':
      case 'Today':
        return _kPrimary;
      default:
        return _kDanger;
    }
  }
}

// ── _QuickChip: Minimal chip with blue animated underline on hover ─────────────
class _QuickChip extends StatefulWidget {
  final IconData icon;
  final String label;
  final int count;
  final bool isLoading;
  final VoidCallback onTap;
  final bool isDark;

  const _QuickChip({
    required this.icon,
    required this.label,
    required this.count,
    required this.isLoading,
    required this.onTap,
    required this.isDark,
  });

  @override
  State<_QuickChip> createState() => _QuickChipState();
}

// ── _UnderlinePainter: Draws animated underline matching exact text width ─────
class _UnderlinePainter extends CustomPainter {
  final double progress;
  final Color color;

  _UnderlinePainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.0) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final y = size.height - 1.0;
    final endX = size.width * progress;
    canvas.drawLine(Offset(0, y), Offset(endX, y), paint);
  }

  @override
  bool shouldRepaint(_UnderlinePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class _QuickChipState extends State<_QuickChip>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  bool _isHovering = false;
  late final AnimationController _underlineCtrl;
  late final Animation<double> _underlineAnim;

  @override
  void initState() {
    super.initState();
    _underlineCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _underlineAnim = CurvedAnimation(
      parent: _underlineCtrl,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _underlineCtrl.dispose();
    super.dispose();
  }

  void _onEnter(PointerEnterEvent _) {
    _isHovering = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_isHovering && !_hovered) {
        setState(() => _hovered = true);
        _underlineCtrl.forward();
      }
    });
  }

  void _onExit(PointerExitEvent _) {
    _isHovering = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_isHovering && _hovered) {
        setState(() => _hovered = false);
        _underlineCtrl.reverse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    const kBlue = Color(0xFF3B82F6);
    final isDark = widget.isDark;

    final borderColor = _hovered
        ? kBlue
        : (isDark
            ? Colors.white.withValues(alpha: 0.12)
            : const Color(0xFFCBD5E1));

    final bgColor = _hovered
        ? kBlue.withValues(alpha: isDark ? 0.12 : 0.08)
        : (isDark
            ? const Color(0xFF1E293B).withValues(alpha: 0.6)
            : Colors.white);

    final textColor = isDark
        ? (_hovered ? Colors.white : const Color(0xFFE2E8F0))
        : (_hovered ? const Color(0xFF0F172A) : const Color(0xFF334155));

    final iconColor = _hovered
        ? kBlue
        : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: _onEnter,
      onExit: _onExit,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(color: borderColor, width: 1.2),
            boxShadow: _hovered
                ? [
                    BoxShadow(
                      color: kBlue.withValues(alpha: isDark ? 0.22 : 0.14),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.03),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(widget.icon, size: 14, color: iconColor),
              const SizedBox(width: 8),
              // Animated underline precisely matching text width
              AnimatedBuilder(
                animation: _underlineAnim,
                builder: (context, _) {
                  return CustomPaint(
                    foregroundPainter: _UnderlinePainter(
                      progress: _underlineAnim.value,
                      color: kBlue,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                        widget.label,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: textColor,
                          letterSpacing: -0.1,
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
              if (widget.isLoading)
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: kBlue,
                  ),
                )
              else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: _hovered
                        ? kBlue.withValues(alpha: 0.18)
                        : (isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : const Color(0xFFF1F5F9)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${widget.count}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _hovered
                          ? kBlue
                          : (isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B)),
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

