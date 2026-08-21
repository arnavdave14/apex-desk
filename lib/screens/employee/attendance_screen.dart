import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../animations/fade_slide_transition.dart';
import '../../models/attendance_model.dart';
import '../../providers/attendance_provider.dart';
import '../../utils/firebase_stub.dart';

// Import existing widgets
import 'dart:ui';
import 'dart:async';
import '../../widgets/attendance/attendance_hero_banner.dart';

import '../../widgets/attendance/team_presence_chart.dart';
import '../../widgets/attendance/achievements_card.dart';
import '../../widgets/employee/employee_attendance_summary_widget.dart';

import 'package:table_calendar/table_calendar.dart';

import '../../theme/app_colors.dart';

// ─── Premium SaaS Design Constants ────────────────────────────────────────────
const _kPrimary = Color(0xFF7C5CFF);
const _kSuccess = Color(0xFF10B981);
const _kWarning = Color(0xFFF59E0B);
const _kDanger = Color(0xFFEF4444);
const _kRadius = 24.0;

class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  Color get _kBg => Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF0F172A)
      : AppColors.backgroundLight;
  Color get _kCard => Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF1E293B)
      : AppColors.cardLight;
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
            padding: const EdgeInsets.all(32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Hero Banner with shared element transition
                FadeSlideTransition(
                  child: Hero(
                    tag: 'attendance-hero',
                    flightShuttleBuilder:
                        (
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

                // 2. Top Stats Row
                FadeSlideTransition(
                  delay: const Duration(milliseconds: 100),
                  child: () {
                    final attendance = ref.watch(attendanceProvider);
                    final summary = attendance.dashboardData?.monthlySummary;
                    final attPct = summary != null
                        ? '${summary.attendancePercentage.toStringAsFixed(summary.attendancePercentage.truncateToDouble() == summary.attendancePercentage ? 0 : 1)}%'
                        : '0%';
                    final lateStr = summary != null ? '${summary.lateCount}' : '0';
                    final effectiveStr = summary != null ? '${summary.effectiveWorkingDays} Working Days' : 'Effective Working Days';

                    return Wrap(
                      spacing: 24,
                      runSpacing: 24,
                      children: [
                        _buildTodayStatusCard(context, attendance),
                        _buildLiveWorkSessionCard(context, ref),
                        _buildMiniStatCard(
                          context,
                          "Working Hours",
                          attendance.clockOutTime != null || (attendance.dashboardData?.todayState.isClockedOut ?? false)
                              ? ref.watch(attendanceProvider.notifier).currentDuration
                              : (attendance.clockInTime != null || (attendance.dashboardData?.todayState.isClockedIn ?? false)
                                  ? ref.watch(attendanceProvider.notifier).currentDuration
                                  : "00h 00m"),
                          "Target Shift",
                          _kPrimary,
                          LucideIcons.clock,
                        ),
                        _buildMiniStatCard(
                          context,
                          "This Month",
                          attPct,
                          effectiveStr,
                          _kWarning,
                          LucideIcons.trendingUp,
                        ),
                        _buildMiniStatCard(
                          context,
                          "Late Arrivals",
                          lateStr,
                          "This Month",
                          _kDanger,
                          LucideIcons.alertCircle,
                        ),
                      ],
                    );
                  }(),
                ),
                const SizedBox(height: 32),

                // 3. Middle Section: Timeline, Calendar, Team Presence, Break Tracker
                if (isDesktop)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Left Column (Timeline)
                      Expanded(
                        flex: 5,
                        child: Column(
                          children: [
                            FadeSlideTransition(
                              delay: const Duration(milliseconds: 200),
                              child: _buildTimelineCard(context, ref),
                            ),
                            const SizedBox(height: 24),
                            FadeSlideTransition(
                              delay: const Duration(milliseconds: 250),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _buildMiniStatCard(
                                      context,
                                      "Total Days",
                                      ref.watch(attendanceProvider).dashboardData != null
                                          ? "${ref.watch(attendanceProvider).dashboardData!.monthlySummary.presentCount} / ${ref.watch(attendanceProvider).dashboardData!.monthlySummary.scheduledWorkingDays}"
                                          : "0 / 0",
                                      "Present Days",
                                      const Color(0xFF0EA5E9),
                                      LucideIcons.calendarDays,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 24),
                      // Middle Column (Calendar)
                      Expanded(
                        flex: 4,
                        child: FadeSlideTransition(
                          delay: const Duration(milliseconds: 300),
                          child: _buildSmartCalendarCard(context),
                        ),
                      ),
                      const SizedBox(width: 24),
                      // Right Column (Team Presence & Break)
                      Expanded(
                        flex: 3,
                        child: FadeSlideTransition(
                          delay: const Duration(milliseconds: 500),
                          child: TeamPresenceChart(isDark: isDark),
                        ),
                      ),
                    ],
                  )
                else
                  Column(
                    children: [
                      FadeSlideTransition(
                        delay: const Duration(milliseconds: 200),
                        child: _buildTimelineCard(context, ref),
                      ),
                      const SizedBox(height: 24),
                      FadeSlideTransition(
                        delay: const Duration(milliseconds: 250),
                        child: _buildMiniStatCard(
                          context,
                          "Total Days",
                          "15 / 20",
                          "Present Days",
                          const Color(0xFF0EA5E9),
                          LucideIcons.calendarDays,
                        ),
                      ),
                      const SizedBox(height: 24),
                      FadeSlideTransition(
                        delay: const Duration(milliseconds: 300),
                        child: _buildSmartCalendarCard(context),
                      ),
                      const SizedBox(height: 24),

                      const SizedBox(height: 24),
                      FadeSlideTransition(
                        delay: const Duration(milliseconds: 500),
                        child: TeamPresenceChart(isDark: isDark),
                      ),
                    ],
                  ),

                const SizedBox(height: 32),

                // 4. Bottom Section: Achievements, Salary Preview (always visible)
                if (isDesktop)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 4,
                        child: FadeSlideTransition(
                          delay: const Duration(milliseconds: 700),
                          child: _buildUpcomingHolidaysCard(context),
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        flex: 4,
                        child: FadeSlideTransition(
                          delay: const Duration(milliseconds: 800),
                          child: _buildAnnouncementCard(context),
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        flex: 4,
                        child: FadeSlideTransition(
                          delay: const Duration(milliseconds: 900),
                          child: AchievementsCard(isDark: isDark),
                        ),
                      ),
                    ],
                  )
                else
                  Column(
                    children: [
                      FadeSlideTransition(
                        delay: const Duration(milliseconds: 700),
                        child: _buildUpcomingHolidaysCard(context),
                      ),
                      const SizedBox(height: 24),
                      FadeSlideTransition(
                        delay: const Duration(milliseconds: 800),
                        child: _buildAnnouncementCard(context),
                      ),
                      const SizedBox(height: 24),
                      FadeSlideTransition(
                        delay: const Duration(milliseconds: 900),
                        child: AchievementsCard(isDark: isDark),
                      ),
                    ],
                  ),
                const SizedBox(height: 80),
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
    double? width,
    EdgeInsetsGeometry? padding,
  }) {
    return Container(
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

  Widget _buildEmptyCard(
    BuildContext context,
    String header,
    IconData icon,
    Color color,
    String title,
    String subtitle,
  ) {
    return _buildCard(
      context,
      padding: const EdgeInsets.all(24),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  color.withValues(alpha: 0.2),
                  color.withValues(alpha: 0.05),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withValues(alpha: 0.2)),
            ),
            child: Icon(icon, color: color, size: 28),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  header,
                  style: TextStyle(
                    fontSize: 12,
                    color: color,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: _kTextPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13,
                    color: _kTextSecondary,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTodayStatusCard(BuildContext context, AttendanceState attendance) {
    final todayState = attendance.dashboardData?.todayState;
    String statusTitle = "Not Started";
    String statusSubtitle = "Clock in to start your work session.";
    Color statusColor = _kTextSecondary;
    IconData statusIcon = LucideIcons.circle;

    if (todayState != null) {
      if (todayState.isClockedOut) {
        statusTitle = todayState.status == 'HALF_DAY' ? "Half Day" : (todayState.lateMinutes > 0 ? "Late Clock Out" : "Completed");
        statusSubtitle = "Punched out at ${todayState.punchOut ?? ''}.";
        statusColor = const Color(0xFF6366F1);
        statusIcon = LucideIcons.checkCheck;
      } else if (todayState.isClockedIn) {
        statusTitle = todayState.lateMinutes > 0 ? "Late Arrival" : "On Time";
        statusSubtitle = todayState.lateMinutes > 0 ? "Late by ${todayState.lateMinutes} mins." : "Great! You're on track today.";
        statusColor = todayState.lateMinutes > 0 ? _kWarning : _kSuccess;
        statusIcon = todayState.lateMinutes > 0 ? LucideIcons.alertCircle : LucideIcons.checkCircle;
      } else if (todayState.isHoliday) {
        statusTitle = "Holiday";
        statusSubtitle = todayState.holidayName ?? "Public Holiday";
        statusColor = const Color(0xFF64748B);
        statusIcon = LucideIcons.partyPopper;
      } else if (todayState.isWeekoff) {
        statusTitle = "Week Off";
        statusSubtitle = "Enjoy your weekend!";
        statusColor = const Color(0xFF64748B);
        statusIcon = LucideIcons.palmtree;
      }
    }

    return _buildCard(
      context,
      width: 220,
      padding: const EdgeInsets.all(24),
      Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "Today's Status",
                    style: TextStyle(
                      fontSize: 12,
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      statusIcon,
                      color: statusColor,
                      size: 14,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                statusTitle,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 24,
                  color: _kTextPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                statusSubtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: _kTextSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStatCard(
    BuildContext context,
    String title,
    String value,
    String subtitle,
    Color color,
    IconData icon,
  ) {
    return _buildCard(
      context,
      width: 180,
      padding: const EdgeInsets.all(24),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  color: color,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 16),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 22,
              color: _kTextPrimary,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 11,
              color: _kTextSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveWorkSessionCard(BuildContext context, WidgetRef ref) {
    final attendance = ref.watch(attendanceProvider);
    final todayState = attendance.dashboardData?.todayState;
    final isClockedIn = todayState?.isClockedIn ?? (attendance.clockInTime != null && attendance.clockOutTime == null);

    final startStr = attendance.dashboardData?.officeSettings.workDayStart ?? "09:00";
    final endStr = attendance.dashboardData?.officeSettings.workDayEnd ?? "18:00";
    final startParts = startStr.split(':');
    final endParts = endStr.split(':');
    final startH = int.tryParse(startParts[0]) ?? 9;
    final startM = startParts.length > 1 ? (int.tryParse(startParts[1]) ?? 0) : 0;
    final endH = int.tryParse(endParts[0]) ?? 18;
    final endM = endParts.length > 1 ? (int.tryParse(endParts[1]) ?? 0) : 0;
    final targetSeconds = (endH * 60 + endM - (startH * 60 + startM)) * 60;
    final validTargetSeconds = targetSeconds > 0 ? targetSeconds : (9 * 3600);

    final checkInLabel = todayState?.punchIn != null ? "Clock In: ${todayState!.punchIn}" : (attendance.clockInTime != null ? "Clock In: 09:00 AM" : "Not started yet");
    final logoutLabel = todayState?.punchOut != null ? "Clock Out: ${todayState!.punchOut}" : "Est. Logout: $endStr";

    return _buildCard(
      context,
      width: 280,
      padding: const EdgeInsets.all(24),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                "Live Work Session",
                style: TextStyle(
                  color: _kPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  letterSpacing: 0.3,
                ),
              ),
              if (isClockedIn)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _kSuccess.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: _kSuccess.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: _kSuccess,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        "LIVE",
                        style: TextStyle(
                          color: _kSuccess,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [LiveAttendanceClockText(attendanceState: attendance)],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: (isClockedIn || (todayState?.isClockedOut ?? false))
                  ? (ref.read(attendanceProvider.notifier).currentDurationInSeconds / validTargetSeconds).clamp(0.0, 1.0)
                  : 0.0,
              minHeight: 6,
              backgroundColor: _kBg,
              valueColor: const AlwaysStoppedAnimation<Color>(_kPrimary),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                checkInLabel,
                style: TextStyle(
                  fontSize: 11,
                  color: _kTextSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                logoutLabel,
                style: TextStyle(
                  fontSize: 11,
                  color: _kTextSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineCard(BuildContext context, WidgetRef ref) {
    return const EmployeeAttendanceSummaryWidget();
  }

  Widget _buildSmartCalendarCard(BuildContext context) {
    return _buildCard(
      context,
      padding: const EdgeInsets.all(32),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Attendance Calendar",
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  color: _kTextPrimary,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),
          LiveCalendar(isDark: Theme.of(context).brightness == Brightness.dark),
        ],
      ),
    );
  }

  Widget _buildAnnouncementCard(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('announcements')
          .orderBy('timestamp', descending: true)
          .limit(1)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return _buildEmptyCard(
            context,
            "Announcements",
            LucideIcons.megaphone,
            _kPrimary,
            "No New Announcements",
            "You're all caught up! No recent announcements.",
          );
        }

        final data = snapshot.data!.docs.first.data();
        final title = data['title'] ?? 'Announcement';
        final description = data['description'] ?? '';
        final timestamp = data['timestamp'] as Timestamp?;
        final dateStr = timestamp != null
            ? DateTime.fromMillisecondsSinceEpoch(
                timestamp.millisecondsSinceEpoch,
              ).toString().split(' ')[0]
            : 'Recently';

        return _buildCard(
          context,
          padding: const EdgeInsets.all(24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      _kPrimary.withValues(alpha: 0.2),
                      _kPrimary.withValues(alpha: 0.05),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _kPrimary.withValues(alpha: 0.2)),
                ),
                child: const Icon(
                  LucideIcons.megaphone,
                  color: _kPrimary,
                  size: 28,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Flexible(
                          child: Text(
                            "Announcements",
                            style: TextStyle(
                              fontSize: 12,
                              color: _kPrimary,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          dateStr,
                          style: TextStyle(
                            fontSize: 10,
                            color: _kTextSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: _kTextPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 13,
                        color: _kTextSecondary,
                        fontWeight: FontWeight.w500,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildUpcomingHolidaysCard(BuildContext context) {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('holidays')
          .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(startOfDay))
          .orderBy('date')
          .limit(1)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return _buildEmptyCard(
            context,
            "Upcoming Holidays",
            LucideIcons.calendarDays,
            _kSuccess,
            "No Upcoming Holidays",
            "There are no public holidays scheduled in the near future.",
          );
        }

        final data = snapshot.data!.docs.first.data();
        final name = data['name'] ?? 'Holiday';
        final type = data['type'] ?? 'Public Holiday';
        final timestamp = data['date'] as Timestamp?;
        final dateObj = timestamp != null
            ? DateTime.fromMillisecondsSinceEpoch(
                timestamp.millisecondsSinceEpoch,
              )
            : DateTime.now();

        final monthStr = [
          'Jan',
          'Feb',
          'Mar',
          'Apr',
          'May',
          'Jun',
          'Jul',
          'Aug',
          'Sep',
          'Oct',
          'Nov',
          'Dec',
        ][dateObj.month - 1];
        final dayStr = [
          'Mon',
          'Tue',
          'Wed',
          'Thu',
          'Fri',
          'Sat',
          'Sun',
        ][dateObj.weekday - 1];
        final formattedDate = "$monthStr ${dateObj.day} • $dayStr • $type";

        return _buildCard(
          context,
          padding: const EdgeInsets.all(24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      _kSuccess.withValues(alpha: 0.2),
                      _kSuccess.withValues(alpha: 0.05),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _kSuccess.withValues(alpha: 0.2)),
                ),
                child: Icon(
                  LucideIcons.calendarDays,
                  color: _kSuccess,
                  size: 28,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Flexible(
                          child: Text(
                            "Upcoming Holidays",
                            style: TextStyle(
                              fontSize: 12,
                              color: _kSuccess,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          "Upcoming",
                          style: TextStyle(
                            fontSize: 10,
                            color: _kTextSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: Colors.white,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      formattedDate,
                      style: TextStyle(
                        fontSize: 13,
                        color: _kTextSecondary,
                        fontWeight: FontWeight.w500,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class LiveAttendanceClockText extends ConsumerWidget {
  final AttendanceState attendanceState;

  const LiveAttendanceClockText({super.key, required this.attendanceState});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = TextStyle(
      fontWeight: FontWeight.w800,
      fontSize: 24,
      color: Theme.of(context).brightness == Brightness.dark
          ? Colors.white
          : AppColors.textPrimaryLight,
      letterSpacing: -0.5,
    );

    if (attendanceState.clockInTime == null ||
        attendanceState.clockOutTime != null) {
      return Text("00h 00m 00s", style: style);
    }

    return StreamBuilder(
      stream: Stream.periodic(const Duration(seconds: 1)),
      builder: (context, snapshot) {
        final durationText = ref
            .read(attendanceProvider.notifier)
            .currentDuration;
        return Text(durationText, style: style);
      },
    );
  }
}

const _kLeave = Color(0xFFA855F7); // Purple Leave
const _kHoliday = Color(0xFF64748B); // Gray Holiday

class LiveCalendar extends ConsumerStatefulWidget {
  final bool isDark;

  const LiveCalendar({super.key, required this.isDark});

  @override
  ConsumerState<LiveCalendar> createState() => _LiveCalendarState();
}

class _LiveCalendarState extends ConsumerState<LiveCalendar>
    with SingleTickerProviderStateMixin {
  late DateTime _currentDate;
  Timer? _midnightTimer;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _currentDate = DateTime.now();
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
    _midnightTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      final now = DateTime.now();
      if (now.day != _currentDate.day) {
        setState(() {
          _currentDate = now;
        });
      }
    });
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final attendance = ref.watch(attendanceProvider);
    final calendarDays = attendance.dashboardData?.calendarDays ?? [];
    final kTextSecondary = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF94A3B8)
        : AppColors.textSecondaryLight;

    return Column(
      children: [
        TableCalendar(
          firstDay: DateTime.utc(2020, 1, 1),
          lastDay: DateTime.utc(2030, 12, 31),
          focusedDay: attendance.selectedMonth,
          currentDay: DateTime.now(),
          onPageChanged: (focusedDay) {
            ref.read(attendanceProvider.notifier).setMonth(focusedDay);
          },
          headerStyle: HeaderStyle(
            formatButtonVisible: false,
            titleCentered: true,
            leftChevronIcon: Icon(
              Icons.chevron_left,
              color: widget.isDark ? Colors.white : AppColors.textPrimaryLight,
            ),
            rightChevronIcon: Icon(
              Icons.chevron_right,
              color: widget.isDark ? Colors.white : AppColors.textPrimaryLight,
            ),
            titleTextStyle: TextStyle(
              color: widget.isDark ? Colors.white : AppColors.textPrimaryLight,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          daysOfWeekStyle: DaysOfWeekStyle(
            weekdayStyle: TextStyle(
              color: kTextSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            weekendStyle: TextStyle(
              color: kTextSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          calendarStyle: const CalendarStyle(outsideDaysVisible: false),
          calendarBuilders: CalendarBuilders(
            defaultBuilder: (context, date, _) =>
                _buildCalendarCell(date, calendarDays, false),
            todayBuilder: (context, date, _) =>
                _buildCalendarCell(date, calendarDays, true),
            disabledBuilder: (context, date, _) => const SizedBox(),
            outsideBuilder: (context, date, _) => const SizedBox(),
          ),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            _buildLegend(_kSuccess, "Present"),
            _buildLegend(_kWarning, "Late"),
            _buildLegend(_kDanger, "Absent"),
            _buildLegend(_kLeave, "Leave"),
            _buildLegend(_kPrimary, "Today"),
            _buildLegend(_kHoliday, "Holiday/Weekend"),
          ],
        ),
      ],
    );
  }

  Widget _buildCalendarCell(
    DateTime date,
    List<CalendarDayDataModel> calendarDays,
    bool isToday,
  ) {
    final day = date.day;
    final dateStr = "${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
    CalendarDayDataModel? dayData;
    try {
      dayData = calendarDays.firstWhere((cd) => cd.day == day && cd.date == dateStr);
    } catch (_) {}

    Color? bgColor;
    Color textColor = widget.isDark ? Colors.white : AppColors.textPrimaryLight;
    String status = dayData?.status ?? 'None';
    final isFuture = dayData?.isFuture ?? false;

    if (dayData != null) {
      if (dayData.isToday) {
        status = 'Today';
        bgColor = _kPrimary;
        textColor = Colors.white;
      } else if (dayData.isFuture) {
        bgColor = Colors.transparent;
        textColor = widget.isDark ? Colors.white70 : AppColors.textSecondaryLight;
      } else if (dayData.status == 'Present' ||
          dayData.status == 'Worked on Week Off' ||
          dayData.status == 'Worked on Holiday') {
        bgColor = _kSuccess.withValues(alpha: 0.12);
        textColor = _kSuccess;
      } else if (dayData.status == 'Late' || dayData.status == 'Half Day') {
        bgColor = _kWarning.withValues(alpha: 0.15);
        textColor = _kWarning;
      } else if (dayData.status == 'Leave') {
        bgColor = _kLeave.withValues(alpha: 0.15);
        textColor = _kLeave;
      } else if (dayData.status == 'Holiday') {
        bgColor = _kHoliday.withValues(alpha: 0.15);
        textColor = _kHoliday;
      } else if (dayData.status == 'Week Off') {
        bgColor = _kHoliday.withValues(alpha: 0.15);
        textColor = _kHoliday;
      } else {
        bgColor = _kDanger.withValues(alpha: 0.15);
        textColor = _kDanger;
      }
    }

    Widget cell = Container(
      margin: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: !isToday
            ? Border.all(color: textColor.withValues(alpha: 0.3))
            : null,
      ),
      alignment: Alignment.center,
      child: Text(
        "$day",
        style: TextStyle(
          color: textColor,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    if (isToday) {
      cell = AnimatedBuilder(
        animation: _pulseAnimation,
        builder: (context, child) {
          return Container(
            margin: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: _kPrimary.withValues(
                    alpha: 0.4 + (_pulseAnimation.value * 0.4),
                  ),
                  blurRadius: 8 + (12 * _pulseAnimation.value),
                  spreadRadius: 1 + (3 * _pulseAnimation.value),
                ),
              ],
            ),
            child: child,
          );
        },
        child: Container(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            "$day",
            style: TextStyle(
              color: textColor,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    } else if (isFuture && !isToday) {
      cell = Opacity(opacity: 0.4, child: cell);
    }

    return _PremiumTooltipWrapper(
      dayData: dayData,
      status: status,
      day: day,
      child: cell,
    );
  }

  Widget _buildLegend(Color color, String text) {
    final kTextSecondary = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF94A3B8)
        : AppColors.textSecondaryLight;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            fontSize: 11,
            color: kTextSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _PremiumTooltipWrapper extends StatefulWidget {
  final Widget child;
  final String status;
  final int day;
  final CalendarDayDataModel? dayData;

  const _PremiumTooltipWrapper({
    required this.child,
    required this.status,
    required this.day,
    this.dayData,
  });

  @override
  State<_PremiumTooltipWrapper> createState() => _PremiumTooltipWrapperState();
}

class _PremiumTooltipWrapperState extends State<_PremiumTooltipWrapper>
    with SingleTickerProviderStateMixin {
  OverlayEntry? _overlayEntry;
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
      reverseDuration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(
      begin: 0.95,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeIn));
  }

  @override
  void dispose() {
    _overlayEntry?.remove();
    _overlayEntry = null;
    _controller.dispose();
    super.dispose();
  }

  void _showOverlay() {
    if (widget.status == 'None') return;
    if (_isHovered) return;
    _isHovered = true;

    _overlayEntry = _createOverlayEntry();
    Overlay.of(context).insert(_overlayEntry!);
    _controller.forward();
  }

  void _removeOverlay() {
    if (!_isHovered) return;
    _isHovered = false;

    _controller.reverse().then((_) {
      if (!_isHovered && mounted) {
        _overlayEntry?.remove();
        _overlayEntry = null;
      }
    });
  }

  OverlayEntry _createOverlayEntry() {
    final RenderBox? renderBox = context.findRenderObject() as RenderBox?;
    if (renderBox == null) {
      return OverlayEntry(builder: (_) => const SizedBox.shrink());
    }
    final size = renderBox.size;
    final offset = renderBox.localToGlobal(Offset.zero);

    return OverlayEntry(
      builder: (overlayContext) {
        if (!mounted) return const SizedBox.shrink();
        final screenSize = MediaQuery.of(overlayContext).size;
        final tooltipContent = _buildTooltipContent(overlayContext);

        const double tooltipWidth = 190;
        const double tooltipHeight = 110;

        double left = offset.dx + (size.width / 2) - (tooltipWidth / 2);
        if (left < 16) left = 16;
        if (left + tooltipWidth > screenSize.width - 16) {
          left = screenSize.width - tooltipWidth - 16;
        }

        double top = offset.dy - tooltipHeight - 12;
        bool isTop = true;
        if (top < 16) {
          top = offset.dy + size.height + 12;
          isTop = false;
        }

        return Positioned(
          top: top,
          left: left,
          child: Material(
            color: Colors.transparent,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (animContext, child) {
                return Opacity(
                  opacity: _fadeAnimation.value,
                  child: Transform.scale(
                    scale: _scaleAnimation.value,
                    alignment: isTop
                        ? Alignment.bottomCenter
                        : Alignment.topCenter,
                    child: SizedBox(width: tooltipWidth, child: tooltipContent),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildTooltipContent(BuildContext ctx) {
    String title = "";
    String body = "";
    Color accentColor = Theme.of(ctx).brightness == Brightness.dark
        ? Colors.white
        : AppColors.textPrimaryLight;

    if (widget.dayData != null) {
      final dd = widget.dayData!;
      if (dd.status == 'Present' ||
          dd.status == 'Worked on Week Off' ||
          dd.status == 'Worked on Holiday') {
        title = dd.status == 'Worked on Week Off'
            ? "⭐ Worked on Week Off"
            : (dd.status == 'Worked on Holiday'
                ? "⭐ Worked on Holiday"
                : "✅ Present");
        body =
            "Clock In: ${dd.checkIn}\nClock Out: ${dd.checkOut}\nWorking Hours: ${dd.workingHoursStr}${dd.overtimeMinutes > 0 ? '\nOvertime: ${dd.overtimeMinutes} mins' : ''}";
        accentColor = _kSuccess;
      } else if (dd.status == 'Late') {
        title = "⚠ Late Arrival";
        body =
            "Clock In: ${dd.checkIn}\nClock Out: ${dd.checkOut}\nLate By: ${dd.lateMinutes} mins\nWorking Hours: ${dd.workingHoursStr}";
        accentColor = _kWarning;
      } else if (dd.status == 'Half Day') {
        title = "⏳ Half Day";
        body =
            "Clock In: ${dd.checkIn}\nClock Out: ${dd.checkOut}\nWorking Hours: ${dd.workingHoursStr}";
        accentColor = _kWarning;
      } else if (dd.status == 'Leave') {
        title = "📝 Leave Approved";
        body = "Approved Leave Day";
        accentColor = _kLeave;
      } else if (dd.status == 'Holiday') {
        title = "🎉 Public Holiday";
        body = "${dd.holidayName ?? 'Company Holiday'}\nOffice Closed";
        accentColor = _kHoliday;
      } else if (dd.status == 'Week Off') {
        title = "🏖 Weekly Off";
        body = "${dd.fullDayName}\nOffice Closed\nEnjoy your weekend!";
        accentColor = _kHoliday;
      } else if (dd.isToday) {
        title = "📌 Today";
        body = dd.checkIn != "--:--"
            ? "Clock In: ${dd.checkIn}\nStatus: Active"
            : "Current Working Day\nClock In to start your session.";
        accentColor = _kPrimary;
      } else if (dd.isFuture) {
        title = "📅 Upcoming Day";
        body = "Attendance has not been recorded yet.";
        accentColor = Theme.of(ctx).brightness == Brightness.dark
            ? const Color(0xFF94A3B8)
            : AppColors.textSecondaryLight;
      } else {
        title = "❌ Absent";
        body = "No attendance recorded for this scheduled working day.";
        accentColor = _kDanger;
      }
    } else {
      title = "📌 Day ${widget.day}";
      body = "Status: ${widget.status}";
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: (Theme.of(ctx).brightness == Brightness.dark
                    ? const Color(0xFF0F172A)
                    : AppColors.backgroundLight)
                .withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: accentColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                body,
                style: TextStyle(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFFE2E8F0)
                      : AppColors.textSecondaryLight,
                  fontSize: 11,
                  height: 1.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isInteractive =
        !widget.status.contains('Future') && widget.status != 'None';

    return MouseRegion(
      onEnter: (_) => _showOverlay(),
      onExit: (_) => _removeOverlay(),
      cursor: isInteractive ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        onTap: () {
          if (isInteractive) {
            // Interactive tap handler
          }
        },
        child: widget.child,
      ),
    );
  }
}
