import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/notification_provider.dart';
import '../dashboard/premium_content_card.dart';

/// "Live Work Session" — Enterprise Attendance Summary Card for Employee Dashboard
/// Connected live to Riverpod [attendanceProvider].
class EmployeeAttendanceSummaryWidget extends ConsumerStatefulWidget {
  const EmployeeAttendanceSummaryWidget({super.key});

  @override
  ConsumerState<EmployeeAttendanceSummaryWidget> createState() =>
      _EmployeeAttendanceSummaryWidgetState();
}

class _EmployeeAttendanceSummaryWidgetState
    extends ConsumerState<EmployeeAttendanceSummaryWidget> {
  String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);
    return '${hours.toString().padLeft(2, '0')}h ${minutes.toString().padLeft(2, '0')}m ${seconds.toString().padLeft(2, '0')}s';
  }

  String _formatTime(DateTime? time) {
    if (time == null) return '--:--';
    return DateFormat('h:mm a').format(time);
  }

  int _calculateShiftTargetSeconds(String? startStr, String? endStr) {
    if (startStr == null ||
        endStr == null ||
        startStr.isEmpty ||
        endStr.isEmpty) {
      return 9 * 3600; // Default 9 hours (32,400s) if settings not yet loaded
    }
    try {
      final startParts =
          startStr.split(':').map((e) => int.parse(e.trim())).toList();
      final endParts =
          endStr.split(':').map((e) => int.parse(e.trim())).toList();
      if (startParts.length < 2 || endParts.length < 2) return 9 * 3600;

      int startMins = startParts[0] * 60 + startParts[1];
      int endMins = endParts[0] * 60 + endParts[1];

      if (endMins <= startMins) {
        endMins += 24 * 60; // Overnight shift
      }
      final diffSecs = (endMins - startMins) * 60;
      return diffSecs > 0 ? diffSecs : 9 * 3600;
    } catch (_) {
      return 9 * 3600;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final attendance = ref.watch(attendanceProvider);

    final todayState = attendance.dashboardData?.todayState;
    final isActivelyClockedIn = (todayState?.isClockedIn ?? false) ||
        (attendance.clockInTime != null && attendance.clockOutTime == null);
    final isClockedOut = !isActivelyClockedIn &&
        ((todayState?.isClockedOut ?? false) || attendance.clockOutTime != null);
    final isClockedIn = isActivelyClockedIn ||
        isClockedOut ||
        (attendance.clockInTime != null) ||
        (todayState?.punchIn != null && todayState!.punchIn!.isNotEmpty);
    final isOnBreak = attendance.isOnBreak;

    final clockInTime = attendance.clockInTime;
    final clockOutTime = attendance.clockOutTime;

    final isHoliday = todayState?.isHoliday ?? false;
    final isWeekoff = todayState?.isWeekoff ?? false;

    // Calculate status string, color, and icon
    String status = 'Not Started';
    Color statusColor = const Color(0xFF94A3B8);
    String statusEmoji = '⚪';

    if (isClockedOut) {
      status = 'Clocked Out';
      statusColor = const Color(0xFF6366F1);
      statusEmoji = '🔵';
    } else if (isOnBreak) {
      status = 'On Break';
      statusColor = const Color(0xFFF59E0B);
      statusEmoji = '🟡';
    } else if (isClockedIn) {
      status = 'Working';
      statusColor = const Color(0xFF10B981);
      statusEmoji = '🟢';
    } else if (isHoliday) {
      status = todayState?.holidayName ?? 'Holiday';
      statusColor = const Color(0xFF8B5CF6);
      statusEmoji = '🎉';
    } else if (isWeekoff) {
      status = 'Weekoff';
      statusColor = const Color(0xFF3B82F6);
      statusEmoji = '🌴';
    }

    // Live Working Duration
    Duration workedDuration = Duration(seconds: attendance.liveWorkedSeconds);
    if (workedDuration == Duration.zero && clockInTime != null) {
      final end = clockOutTime ?? DateTime.now();
      final elapsed = end.difference(clockInTime);
      workedDuration = elapsed - attendance.totalBreakDuration;
      if (workedDuration.isNegative) workedDuration = Duration.zero;
    }
    final workingHoursStr = _formatDuration(workedDuration);

    // Dynamic shift target & progress calculation
    final startStr =
        attendance.dashboardData?.officeSettings.workDayStart ?? '09:00';
    final endStr =
        attendance.dashboardData?.officeSettings.workDayEnd ?? '18:00';
    final targetSeconds = _calculateShiftTargetSeconds(startStr, endStr);
    final progressPct = targetSeconds > 0
        ? (workedDuration.inSeconds / targetSeconds).clamp(0.0, 1.0)
        : 0.0;

    final shiftTimeStr = '$startStr – $endStr';
    final todayOtMins =
        attendance.dashboardData?.todayState.overtimeMinutes ?? 0;
    final overtimeStr = todayOtMins > 0
        ? '${(todayOtMins ~/ 60).toString().padLeft(2, '0')}h ${(todayOtMins % 60).toString().padLeft(2, '0')}m'
        : (attendance.dashboardData?.monthlySummary.overtimeDurationStr ??
            '00h 00m');

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 460;
        return SizedBox(
          height: isCompact ? null : 380,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 380),
            child: PremiumContentCard(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // ── 1. Header Row ───────────────────────────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981)
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                LucideIcons.timer,
                                color: Color(0xFF10B981),
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Live Work Session",
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF1E293B),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    "Today's Attendance Ticker",
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark
                                          ? Colors.white54
                                          : Colors.black54,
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

                      // Current Status Pill (Pulsing when Working)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: statusColor.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isClockedIn && !isClockedOut && !isOnBreak)
                              Container(
                                width: 7,
                                height: 7,
                                margin: const EdgeInsets.only(right: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981),
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF10B981)
                                          .withValues(alpha: 0.5),
                                      blurRadius: 4,
                                      spreadRadius: 1,
                                    ),
                                  ],
                                ),
                              )
                            else
                              Text(statusEmoji,
                                  style: const TextStyle(fontSize: 10)),
                            const SizedBox(width: 4),
                            Text(
                              status.toUpperCase(),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                                color: statusColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  // ── 2. Live Digital Timer & Shift Progress Track ──────────────
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 14),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? [
                                const Color(0xFF1E293B).withValues(alpha: 0.6),
                                const Color(0xFF064E3B).withValues(alpha: 0.15),
                              ]
                            : [
                                const Color(0xFFF8FAFC),
                                const Color(0xFFECFDF5).withValues(alpha: 0.8),
                              ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.10)
                            : const Color(0xFF10B981).withValues(alpha: 0.25),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.08 : 0.04),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (isClockedIn && !isClockedOut && !isOnBreak)
                                    Container(
                                      width: 8,
                                      height: 8,
                                      margin: const EdgeInsets.only(right: 8),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF10B981),
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(0xFF10B981).withValues(alpha: 0.8),
                                            blurRadius: 6,
                                            spreadRadius: 1,
                                          ),
                                        ],
                                      ),
                                    ),
                                  Flexible(
                                    child: _LiveDurationTimer(
                                      clockInTime: clockInTime,
                                      clockOutTime: clockOutTime,
                                      totalBreakDuration:
                                          attendance.totalBreakDuration,
                                      isClockedIn: isClockedIn,
                                      isClockedOut: isClockedOut,
                                      isDark: isDark,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08),
                                ),
                              ),
                              child: Text(
                                'Shift: $shiftTimeStr',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color:
                                      isDark ? Colors.white70 : const Color(0xFF334155),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Dynamic Shift Progress Indicator with Gradient Fill
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween<double>(begin: 0, end: progressPct),
                            duration: const Duration(milliseconds: 800),
                            curve: Curves.easeOutCubic,
                            builder: (context, value, _) {
                              return Container(
                                height: 7,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : const Color(0xFFE2E8F0),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: value.clamp(0.02, 1.0),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: isClockedOut
                                            ? const [Color(0xFF6366F1), Color(0xFF818CF8)]
                                            : (isOnBreak
                                                ? const [Color(0xFFF59E0B), Color(0xFFFBBF24)]
                                                : const [Color(0xFF10B981), Color(0xFF34D399)]),
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                      boxShadow: [
                                        BoxShadow(
                                          color: (isClockedOut
                                                  ? const Color(0xFF6366F1)
                                                  : const Color(0xFF10B981))
                                              .withValues(alpha: 0.4),
                                          blurRadius: 4,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 8),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                isClockedIn
                                    ? 'Clock In: ${_formatTime(clockInTime)}'
                                    : 'Not clocked in yet today',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color:
                                      isDark ? Colors.white54 : Colors.black54,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                isClockedOut
                                    ? 'Clock Out: ${_formatTime(clockOutTime)}'
                                    : 'Est. Logout: $endStr',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color:
                                      isDark ? Colors.white54 : Colors.black54,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // ── 3. Action Buttons ──────────────────────────────────────────
                  if (isHoliday || isWeekoff)
                    _buildHolidayOrWeekoffBanner(
                        isDark,
                        isHoliday
                            ? (todayState?.holidayName ?? 'Holiday')
                            : 'Weekoff')
                  else if (!isClockedIn)
                    _buildClockInButton(ref)
                  else if (isClockedOut)
                    _buildClockedOutSection(
                        isDark, clockOutTime, workedDuration, targetSeconds, ref)
                  else
                    Row(
                      children: [
                        Expanded(
                          child: _buildBreakButton(ref, isOnBreak),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildClockOutButton(
                              ref, workedDuration, targetSeconds, shiftTimeStr),
                        ),
                      ],
                    ),

                  const SizedBox(height: 12),

                  // ── 4. Bottom Summary Row (Responsive Wrap Guard) ──────────────
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.03)
                          : Colors.black.withValues(alpha: 0.025),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : Colors.black.withValues(alpha: 0.05),
                      ),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isCompact = constraints.maxWidth < 460;
                        if (isCompact) {
                          return Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: _summaryMetric(
                                      'Worked Today',
                                      workingHoursStr,
                                      LucideIcons.timer,
                                      const Color(0xFF10B981),
                                      isDark,
                                      isTabular: true,
                                    ),
                                  ),
                                  _verticalDivider(isDark),
                                  Expanded(
                                    child: _summaryMetric(
                                      'Break Duration',
                                      '${attendance.totalBreakDuration.inMinutes} mins',
                                      LucideIcons.coffee,
                                      const Color(0xFFF59E0B),
                                      isDark,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Divider(
                                  height: 1,
                                  color:
                                      isDark ? Colors.white12 : Colors.black12),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: _summaryMetric(
                                      "Today's Shift",
                                      shiftTimeStr,
                                      LucideIcons.sun,
                                      const Color(0xFF3B82F6),
                                      isDark,
                                    ),
                                  ),
                                  _verticalDivider(isDark),
                                  Expanded(
                                    child: _summaryMetric(
                                      'Overtime',
                                      overtimeStr,
                                      LucideIcons.zap,
                                      const Color(0xFF8B5CF6),
                                      isDark,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(
                              child: _summaryMetric(
                                'Worked Today',
                                workingHoursStr,
                                LucideIcons.timer,
                                const Color(0xFF10B981),
                                isDark,
                                isTabular: true,
                              ),
                            ),
                            _verticalDivider(isDark),
                            Expanded(
                              child: _summaryMetric(
                                'Break Duration',
                                '${attendance.totalBreakDuration.inMinutes} mins',
                                LucideIcons.coffee,
                                const Color(0xFFF59E0B),
                                isDark,
                              ),
                            ),
                            _verticalDivider(isDark),
                            Expanded(
                              child: _summaryMetric(
                                "Today's Shift",
                                shiftTimeStr,
                                LucideIcons.sun,
                                const Color(0xFF3B82F6),
                                isDark,
                              ),
                            ),
                            _verticalDivider(isDark),
                            Expanded(
                              child: _summaryMetric(
                                'Overtime',
                                overtimeStr,
                                LucideIcons.zap,
                                const Color(0xFF8B5CF6),
                                isDark,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildClockInButton(WidgetRef ref) {
    return SizedBox(
      width: double.infinity,
      height: 42,
      child: ElevatedButton.icon(
        onPressed: () async {
          final error = await ref.read(attendanceProvider.notifier).clockIn();
          if (error != null) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(error),
                  backgroundColor: const Color(0xFFEF4444),
                ),
              );
            }
          } else {
            ref.read(notificationProvider.notifier).addNotification(
                  AppNotification(
                    title: 'Clocked In Successfully',
                    message:
                        'Work session started at ${_formatTime(DateTime.now())}.',
                    time: 'Just now',
                    icon: LucideIcons.logIn,
                    category: 'Attendance',
                  ),
                );
          }
        },
        icon: const Icon(LucideIcons.logIn, size: 16, color: Colors.white),
        label: const Text(
          'Clock In Now',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF10B981),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _buildBreakButton(WidgetRef ref, bool isOnBreak) {
    return SizedBox(
      height: 44,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isOnBreak
                ? [const Color(0xFF10B981), const Color(0xFF059669)]
                : [const Color(0xFFF59E0B), const Color(0xFFD97706)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: (isOnBreak ? const Color(0xFF10B981) : const Color(0xFFF59E0B))
                  .withValues(alpha: 0.30),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ElevatedButton.icon(
          onPressed: () {
            if (isOnBreak) {
              ref.read(attendanceProvider.notifier).endBreak();
            } else {
              ref.read(attendanceProvider.notifier).startBreak();
            }
          },
          icon: Icon(
            isOnBreak ? LucideIcons.play : LucideIcons.coffee,
            size: 15,
            color: Colors.white,
          ),
          label: Text(
            isOnBreak ? 'Resume Work' : 'Take Break',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              letterSpacing: 0.2,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmAndClockOut(
    WidgetRef ref,
    Duration workedDuration,
    int targetSeconds,
    String shiftTimeStr,
  ) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final workedMins = workedDuration.inMinutes;
    final isEarly = workedDuration.inSeconds < targetSeconds;
    final isVeryEarly = workedMins < 240; // Less than half day minimum (4 hours)

    final result = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        actionsPadding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: (isVeryEarly ? const Color(0xFFEF4444) : const Color(0xFFF59E0B))
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isVeryEarly ? LucideIcons.alertTriangle : LucideIcons.logOut,
                color: isVeryEarly ? const Color(0xFFEF4444) : const Color(0xFFF59E0B),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                isVeryEarly ? 'Early Clock-Out Warning' : 'Confirm Clock-Out',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You have recorded ${_formatDuration(workedDuration)} of work today.',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : const Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 10),
            if (isVeryEarly)
              Container(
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
                    const Icon(LucideIcons.alertCircle, size: 16, color: Color(0xFFEF4444)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Standard shift is $shiftTimeStr. Clocking out now marks today as Under Hours / Half Day.\n\nDid you click by mistake, or do you want to step away temporarily? Choose "Take a Break" to keep your shift active.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (isEarly)
              Text(
                'Standard shift is $shiftTimeStr. Are you sure you want to end your shift early?',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              )
            else
              Text(
                'Ready to end your work session for today?',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('cancel'),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ),
          if (isVeryEarly)
            ElevatedButton.icon(
              onPressed: () => Navigator.of(ctx).pop('break'),
              icon: const Icon(LucideIcons.coffee, size: 14),
              label: const Text('Take a Break Instead'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF59E0B),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop('clock_out'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Confirm Clock Out'),
          ),
        ],
      ),
    );

    if (result == 'break') {
      await ref.read(attendanceProvider.notifier).startBreak();
    } else if (result == 'clock_out') {
      final error = await ref.read(attendanceProvider.notifier).clockOut();
      if (error != null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(error),
              backgroundColor: const Color(0xFFEF4444),
            ),
          );
        }
      } else {
        ref.read(notificationProvider.notifier).addNotification(
              AppNotification(
                title: 'Clocked Out',
                message: 'Ended today\'s work session.',
                time: 'Just now',
                icon: LucideIcons.logOut,
                category: 'Attendance',
              ),
            );
      }
    }
  }

  Widget _buildClockOutButton(
    WidgetRef ref,
    Duration workedDuration,
    int targetSeconds,
    String shiftTimeStr,
  ) {
    return SizedBox(
      height: 44,
      child: OutlinedButton.icon(
        onPressed: () => _confirmAndClockOut(ref, workedDuration, targetSeconds, shiftTimeStr),
        icon: const Icon(LucideIcons.logOut, size: 15, color: Color(0xFFEF4444)),
        label: const Text(
          'Clock Out',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
            color: Color(0xFFEF4444),
          ),
        ),
        style: OutlinedButton.styleFrom(
          side: BorderSide(
            color: const Color(0xFFEF4444).withValues(alpha: 0.65),
            width: 1.3,
          ),
          backgroundColor: const Color(0xFFEF4444).withValues(alpha: 0.05),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }

  Widget _buildClockedOutSection(
    bool isDark,
    DateTime? clockOutTime,
    Duration workedDuration,
    int targetSeconds,
    WidgetRef ref,
  ) {
    final isUnderTarget = workedDuration.inSeconds < targetSeconds;
    final workedDurationStr = _formatDuration(workedDuration);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Status indicator banner
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          decoration: BoxDecoration(
            color: isUnderTarget
                ? const Color(0xFFF59E0B).withValues(alpha: 0.1)
                : const Color(0xFF6366F1).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isUnderTarget
                  ? const Color(0xFFF59E0B).withValues(alpha: 0.3)
                  : const Color(0xFF6366F1).withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            children: [
              Icon(
                isUnderTarget ? LucideIcons.alertTriangle : LucideIcons.checkCircle2,
                size: 15,
                color: isUnderTarget ? const Color(0xFFF59E0B) : const Color(0xFF6366F1),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isUnderTarget
                      ? 'Clocked Out at ${_formatTime(clockOutTime)} • $workedDurationStr logged (Under Shift Target)'
                      : 'Shift Target Met • Clocked Out at ${_formatTime(clockOutTime)} ($workedDurationStr)',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isUnderTarget ? const Color(0xFFD97706) : const Color(0xFF6366F1),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Action Buttons: Resume Shift & Undo Clock-Out
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 40,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    final error = await ref.read(attendanceProvider.notifier).clockIn();
                    if (error != null) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(error),
                            backgroundColor: const Color(0xFFEF4444),
                          ),
                        );
                      }
                    } else {
                      ref.read(notificationProvider.notifier).addNotification(
                            AppNotification(
                              title: 'Shift Resumed',
                              message: 'Resumed work session at ${_formatTime(DateTime.now())}.',
                              time: 'Just now',
                              icon: LucideIcons.play,
                              category: 'Attendance',
                            ),
                          );
                    }
                  },
                  icon: const Icon(LucideIcons.play, size: 15, color: Colors.white),
                  label: const Text(
                    'Resume Shift',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 40,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final error = await ref.read(attendanceProvider.notifier).undoClockOut();
                    if (error != null) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(error),
                            backgroundColor: const Color(0xFFEF4444),
                          ),
                        );
                      }
                    } else {
                      ref.read(notificationProvider.notifier).addNotification(
                            AppNotification(
                              title: 'Clock-Out Undone',
                              message: 'Accidental clock-out reverted. Work session restored.',
                              time: 'Just now',
                              icon: LucideIcons.undo2,
                              category: 'Attendance',
                            ),
                          );
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Accidental clock-out reverted! Work session restored.'),
                            backgroundColor: Color(0xFF10B981),
                          ),
                        );
                      }
                    }
                  },
                  icon: const Icon(LucideIcons.undo2, size: 15, color: Color(0xFF6366F1)),
                  label: const Text(
                    'Undo Clock-Out',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF6366F1),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF6366F1), width: 1.2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildHolidayOrWeekoffBanner(bool isDark, String label) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF8B5CF6).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF8B5CF6).withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(LucideIcons.calendarCheck,
              size: 16, color: Color(0xFF8B5CF6)),
          const SizedBox(width: 8),
          Text(
            'Scheduled Non-Working Day • $label',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Color(0xFF8B5CF6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _verticalDivider(bool isDark) {
    return Container(
      height: 24,
      width: 1,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: isDark
          ? Colors.white.withValues(alpha: 0.08)
          : Colors.black.withValues(alpha: 0.08),
    );
  }

  Widget _summaryMetric(
    String label,
    String val,
    IconData icon,
    Color color,
    bool isDark, {
    bool isTabular = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.08 : 0.05),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.20 : 0.12),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.18 : 0.12),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, size: 13, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  val,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    fontFeatures:
                        isTabular ? const [FontFeature.tabularFigures()] : null,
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
    );
  }
}

class _LiveDurationTimer extends StatefulWidget {
  final DateTime? clockInTime;
  final DateTime? clockOutTime;
  final Duration totalBreakDuration;
  final bool isClockedIn;
  final bool isClockedOut;
  final bool isDark;

  const _LiveDurationTimer({
    required this.clockInTime,
    required this.clockOutTime,
    required this.totalBreakDuration,
    required this.isClockedIn,
    required this.isClockedOut,
    required this.isDark,
  });

  @override
  State<_LiveDurationTimer> createState() => _LiveDurationTimerState();
}

class _LiveDurationTimerState extends State<_LiveDurationTimer> {
  Timer? _timer;
  late Duration _workedDuration;

  @override
  void initState() {
    super.initState();
    _updateDuration();
    if (widget.isClockedIn && !widget.isClockedOut) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _updateDuration());
      });
    }
  }

  @override
  void didUpdateWidget(covariant _LiveDurationTimer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isClockedIn != oldWidget.isClockedIn ||
        widget.isClockedOut != oldWidget.isClockedOut) {
      _timer?.cancel();
      if (widget.isClockedIn && !widget.isClockedOut) {
        _timer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() => _updateDuration());
        });
      }
    }
    _updateDuration();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _updateDuration() {
    _workedDuration = Duration.zero;
    if (widget.isClockedIn && widget.clockInTime != null) {
      final end = widget.clockOutTime ?? DateTime.now();
      final elapsed = end.difference(widget.clockInTime!);
      _workedDuration = elapsed - widget.totalBreakDuration;
      if (_workedDuration.isNegative) _workedDuration = Duration.zero;
    }
  }

  String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);
    return '${hours.toString().padLeft(2, '0')}h ${minutes.toString().padLeft(2, '0')}m ${seconds.toString().padLeft(2, '0')}s';
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _formatDuration(_workedDuration),
      style: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: widget.isClockedOut
            ? (widget.isDark ? Colors.white70 : Colors.black87)
            : (widget.isClockedIn
                ? const Color(0xFF10B981)
                : (widget.isDark ? Colors.white38 : Colors.black38)),
      ),
    );
  }
}
