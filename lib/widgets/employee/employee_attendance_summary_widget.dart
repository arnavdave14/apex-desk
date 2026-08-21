import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/notification_provider.dart';
import '../dashboard/premium_content_card.dart';

/// "Live Work Session" — Enterprise Attendance Summary Card for Employee Dashboard
/// Connected live to SQLite & Riverpod [attendanceProvider].
///
/// Features:
/// - Fixed card height (320px)
/// - Green accent header icon & live status pill (Working 🟢, On Break 🟡, Clocked Out 🔵, Not Started ⚪)
/// - Big live digital time ticker (03h 46m 12s, tabular figures, 1s interval)
/// - Shift progress bar & shift target labels
/// - Interactive Action Buttons: Clock In, Take Break / Resume Work, Clock Out
/// - Bottom summary row: Worked Hours, Break Duration, Shift Schedule, Overtime
class EmployeeAttendanceSummaryWidget extends ConsumerStatefulWidget {
  const EmployeeAttendanceSummaryWidget({super.key});

  @override
  ConsumerState<EmployeeAttendanceSummaryWidget> createState() =>
      _EmployeeAttendanceSummaryWidgetState();
}

class _EmployeeAttendanceSummaryWidgetState
    extends ConsumerState<EmployeeAttendanceSummaryWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.25).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final attendance = ref.watch(attendanceProvider);

    final isClockedIn = attendance.clockInTime != null;
    final isClockedOut = attendance.clockOutTime != null;
    final isOnBreak = attendance.isOnBreak;

    final clockInTime = attendance.clockInTime;
    final clockOutTime = attendance.clockOutTime;

    // Calculate status string & color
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
    }

    // Live Working Duration
    Duration workedDuration = Duration.zero;
    if (isClockedIn) {
      final end = clockOutTime ?? DateTime.now();
      final elapsed = end.difference(clockInTime!);
      workedDuration = elapsed - attendance.totalBreakDuration;
      if (workedDuration.isNegative) workedDuration = Duration.zero;
    }
    final workingHoursStr = _formatDuration(workedDuration);

    // Progress percentage towards 9 hours shift
    final progressPct = (workedDuration.inSeconds / (9 * 3600)).clamp(0.0, 1.0);

    final startStr = attendance.dashboardData?.officeSettings.workDayStart ?? '09:00';
    final endStr = attendance.dashboardData?.officeSettings.workDayEnd ?? '18:00';
    final shiftTimeStr = '$startStr – $endStr';
    final todayOtMins = attendance.dashboardData?.todayState.overtimeMinutes ?? 0;
    final overtimeStr = todayOtMins > 0
        ? '${(todayOtMins ~/ 60).toString().padLeft(2, '0')}h ${(todayOtMins % 60).toString().padLeft(2, '0')}m'
        : (attendance.dashboardData?.monthlySummary.overtimeDurationStr ?? '00h 00m');

    return SizedBox(
      height: 320,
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
                          color: const Color(0xFF10B981).withValues(alpha: 0.15),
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
                                color: isDark ? Colors.white : const Color(0xFF1E293B),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              "Today's Attendance Ticker",
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark ? Colors.white54 : Colors.black54,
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
                        ScaleTransition(
                          scale: _pulseAnimation,
                          child: Container(
                            width: 7,
                            height: 7,
                            margin: const EdgeInsets.only(right: 6),
                            decoration: const BoxDecoration(
                              color: Color(0xFF10B981),
                              shape: BoxShape.circle,
                            ),
                          ),
                        )
                      else
                        Text(statusEmoji, style: const TextStyle(fontSize: 10)),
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

            // ── 2. Live Digital Timer & Shift Progress Track ──────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.03)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.black.withValues(alpha: 0.04),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Flexible(
                        child: _LiveDurationTimer(
                          clockInTime: clockInTime,
                          clockOutTime: clockOutTime,
                          totalBreakDuration: attendance.totalBreakDuration,
                          isClockedIn: isClockedIn,
                          isClockedOut: isClockedOut,
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Schedule: $shiftTimeStr',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white54 : Colors.black54,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Rounded Shift Progress Indicator
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: progressPct),
                      duration: const Duration(milliseconds: 800),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) {
                        return LinearProgressIndicator(
                          value: value,
                          minHeight: 6,
                          backgroundColor: isDark
                              ? Colors.white.withValues(alpha: 0.1)
                              : Colors.black.withValues(alpha: 0.08),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            isClockedOut
                                ? const Color(0xFF6366F1)
                                : (isOnBreak
                                    ? const Color(0xFFF59E0B)
                                    : const Color(0xFF10B981)),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isClockedIn
                            ? 'Clock In: ${_formatTime(clockInTime)}'
                            : 'Not clocked in yet today',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                      Text(
                        isClockedOut
                            ? 'Clock Out: ${_formatTime(clockOutTime)}'
                            : 'Est. Logout: $endStr',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ── 3. Action Buttons ──────────────────────────────────────────
            if (!isClockedIn)
              _buildClockInButton(ref)
            else if (isClockedOut)
              _buildClockedOutBanner(isDark, clockOutTime)
            else
              Row(
                children: [
                  // Break / Resume Button
                  Expanded(
                    child: _buildBreakButton(ref, isOnBreak),
                  ),
                  const SizedBox(width: 12),
                  // Clock Out Button
                  Expanded(
                    child: _buildClockOutButton(ref),
                  ),
                ],
              ),

            // ── 4. Bottom Summary Row ──────────────────────────────────────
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
              child: Row(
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
              ),
            ),
          ],
        ),
      ),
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
                    message: 'Work session started at ${_formatTime(DateTime.now())}.',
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
      height: 42,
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
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor:
              isOnBreak ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _buildClockOutButton(WidgetRef ref) {
    return SizedBox(
      height: 42,
      child: OutlinedButton.icon(
        onPressed: () async {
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
        },
        icon: const Icon(LucideIcons.logOut, size: 15, color: Color(0xFFEF4444)),
        label: const Text(
          'Clock Out',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: Color(0xFFEF4444),
          ),
        ),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Color(0xFFEF4444), width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _buildClockedOutBanner(bool isDark, DateTime? clockOutTime) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF6366F1).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF6366F1).withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(LucideIcons.checkCircle2,
              size: 16, color: Color(0xFF6366F1)),
          const SizedBox(width: 8),
          Text(
            'Shift Completed • Clocked Out at ${_formatTime(clockOutTime)}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Color(0xFF6366F1),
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
    return Row(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                val,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  fontFeatures: isTabular
                      ? const [FontFeature.tabularFigures()]
                      : null,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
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
    if (widget.isClockedIn != oldWidget.isClockedIn || widget.isClockedOut != oldWidget.isClockedOut) {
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

