import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../providers/attendance_provider.dart';

/// Employee Work Status Bar — Compact Work State, Shift Context & Action Bar.
/// Connected live to Riverpod [attendanceProvider].
///
/// Hierarchy: [Status Badge] → [Shift Context & Progress] → [Contextual Action]
class EmployeeWorkStatusBar extends ConsumerStatefulWidget {
  const EmployeeWorkStatusBar({super.key});

  @override
  ConsumerState<EmployeeWorkStatusBar> createState() =>
      _EmployeeWorkStatusBarState();
}

class _EmployeeWorkStatusBarState extends ConsumerState<EmployeeWorkStatusBar> {
  Timer? _tickerTimer;
  bool _isHovered = false;
  bool _isActionInProgress = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _stopTimer();
    super.dispose();
  }

  void _startTimerIfNeeded(bool isWorkingActive) {
    if (isWorkingActive) {
      if (_tickerTimer == null || !_tickerTimer!.isActive) {
        _tickerTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() {});
        });
      }
    } else {
      _stopTimer();
    }
  }

  void _stopTimer() {
    _tickerTimer?.cancel();
    _tickerTimer = null;
  }

  String _formatDurationHM(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    if (hours > 0) {
      return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
    }
    return '${minutes}m';
  }

  int _calculateShiftTargetSeconds(String? startStr, String? endStr) {
    if (startStr == null || endStr == null || startStr.isEmpty || endStr.isEmpty) {
      return 8 * 3600;
    }
    try {
      final startParts = startStr.split(':').map((e) => int.parse(e.trim())).toList();
      final endParts = endStr.split(':').map((e) => int.parse(e.trim())).toList();
      if (startParts.length < 2 || endParts.length < 2) return 8 * 3600;

      int startMins = startParts[0] * 60 + startParts[1];
      int endMins = endParts[0] * 60 + endParts[1];

      if (endMins <= startMins) {
        endMins += 24 * 60;
      }
      final diffSecs = (endMins - startMins) * 60;
      return diffSecs > 0 ? diffSecs : 8 * 3600;
    } catch (_) {
      return 8 * 3600;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth > 800;

    final attendance = ref.watch(attendanceProvider);
    final todayState = attendance.dashboardData?.todayState;
    final officeSettings = attendance.dashboardData?.officeSettings;

    final isClockedIn = todayState != null
        ? todayState.isClockedIn
        : (attendance.clockInTime != null && attendance.clockOutTime == null);
    final isClockedOut = todayState != null
        ? (todayState.isClockedOut && !todayState.isClockedIn)
        : (attendance.clockOutTime != null);
    final isOnBreak = todayState != null
        ? todayState.isOnBreak
        : attendance.isOnBreak;

    final isHoliday = todayState?.isHoliday ?? false;
    final isWeekoff = todayState?.isWeekoff ?? false;

    final isWorkingActive = isClockedIn && !isClockedOut && !isOnBreak;
    
    // Safely update timer status post-frame to prevent mouse_tracker assertion issues during build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _startTimerIfNeeded(isWorkingActive);
      }
    });

    // Determine Work State details
    String statusLabel = 'NOT STARTED';
    Color statusColor = const Color(0xFF64748B);
    IconData statusIcon = LucideIcons.circleDashed;

    if (isClockedOut) {
      statusLabel = 'CLOCKED OUT';
      statusColor = const Color(0xFF6366F1);
      statusIcon = LucideIcons.checkCircle2;
    } else if (isOnBreak) {
      statusLabel = 'ON BREAK';
      statusColor = const Color(0xFFF59E0B);
      statusIcon = LucideIcons.coffee;
    } else if (isClockedIn) {
      statusLabel = 'WORKING';
      statusColor = const Color(0xFF10B981);
      statusIcon = LucideIcons.playCircle;
    } else if (isHoliday) {
      statusLabel = (todayState?.holidayName ?? 'HOLIDAY').toUpperCase();
      statusColor = const Color(0xFF8B5CF6);
      statusIcon = LucideIcons.sparkles;
    } else if (isWeekoff) {
      statusLabel = 'WEEKOFF';
      statusColor = const Color(0xFF3B82F6);
      statusIcon = LucideIcons.palmtree;
    }

    // Calculate Shift Context dynamically from office settings
    final startStr = officeSettings?.workDayStart ?? '09:00';
    final endStr = officeSettings?.workDayEnd ?? '18:00';
    final int targetSeconds = _calculateShiftTargetSeconds(startStr, endStr);
    final targetHoursStr = '${(targetSeconds / 3600).round()}h';
    int workedSeconds = 0;

    if (isClockedOut) {
      if (attendance.clockOutTime != null && attendance.clockInTime != null) {
        workedSeconds = (attendance.clockOutTime!
                .difference(attendance.clockInTime!) -
            attendance.totalBreakDuration)
            .inSeconds;
      } else if (todayState != null) {
        workedSeconds = todayState.workingDurationSeconds;
      }
    } else if (isClockedIn) {
      if (attendance.clockInTime != null) {
        workedSeconds = (DateTime.now().difference(attendance.clockInTime!) -
                attendance.totalBreakDuration)
            .inSeconds;
      } else if (todayState != null) {
        workedSeconds = todayState.workingDurationSeconds;
      }
    }

    if (workedSeconds < 0) workedSeconds = 0;
    final workedDuration = Duration(seconds: workedSeconds);
    final progressRatio = (workedSeconds / targetSeconds).clamp(0.0, 1.0);
    final progressPercent = (progressRatio * 100).toInt();

    // Estimated Shift End
    String shiftEndStr = 'Standard Shift';
    if (isClockedIn && attendance.clockInTime != null) {
      final estimatedEnd =
          attendance.clockInTime!.add(Duration(seconds: targetSeconds));
      shiftEndStr = 'Shift ends ${DateFormat('h:mm a').format(estimatedEnd)}';
    } else if (todayState?.punchIn != null && todayState!.punchIn!.isNotEmpty) {
      shiftEndStr = 'Shift target: $targetHoursStr';
    }

    final isBusy = attendance.isLoading || _isActionInProgress;

    return MouseRegion(
      onEnter: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _isHovered = true); }); },
      onExit: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _isHovered = false); }); },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF10172A).withValues(alpha: 0.78)
                  : Colors.white.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: _isHovered
                    ? (isDark
                          ? Colors.white.withValues(alpha: 0.20)
                          : const Color(0xFF6366F1).withValues(alpha: 0.35))
                    : (isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.white.withValues(alpha: 0.90)),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: isDesktop
                ? Row(
                children: [
                  // 1. Work State Badge
                  _buildStatusBadge(
                    statusLabel: statusLabel,
                    statusColor: statusColor,
                    statusIcon: statusIcon,
                    isDark: isDark,
                  ),

                  const SizedBox(width: 24),

                  // 2. Shift Context & Progress
                  Expanded(
                    child: _buildShiftContext(
                      workedDuration: workedDuration,
                      progressRatio: progressRatio,
                      progressPercent: progressPercent,
                      targetHoursStr: targetHoursStr,
                      shiftEndStr: shiftEndStr,
                      statusColor: statusColor,
                      isDark: isDark,
                    ),
                  ),

                  const SizedBox(width: 24),

                  // 3. Contextual Action Button
                  _buildActionButton(
                    isClockedIn: isClockedIn,
                    isClockedOut: isClockedOut,
                    isOnBreak: isOnBreak,
                    isHoliday: isHoliday,
                    isWeekoff: isWeekoff,
                    isBusy: isBusy,
                    isDark: isDark,
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: _buildStatusBadge(
                          statusLabel: statusLabel,
                          statusColor: statusColor,
                          statusIcon: statusIcon,
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(width: 12),
                      _buildActionButton(
                        isClockedIn: isClockedIn,
                        isClockedOut: isClockedOut,
                        isOnBreak: isOnBreak,
                        isHoliday: isHoliday,
                        isWeekoff: isWeekoff,
                        isBusy: isBusy,
                        isDark: isDark,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildShiftContext(
                    workedDuration: workedDuration,
                    progressRatio: progressRatio,
                    progressPercent: progressPercent,
                    targetHoursStr: targetHoursStr,
                    shiftEndStr: shiftEndStr,
                    statusColor: statusColor,
                    isDark: isDark,
                  ),
                ],
              ),
            ),
          ),
        ),
    );
  }

  Widget _buildStatusBadge({
    required String statusLabel,
    required Color statusColor,
    required IconData statusIcon,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: isDark ? 0.18 : 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(statusIcon, size: 14, color: statusColor),
          const SizedBox(width: 6),
          Text(
            statusLabel,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: statusColor,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShiftContext({
    required Duration workedDuration,
    required double progressRatio,
    required int progressPercent,
    required String targetHoursStr,
    required String shiftEndStr,
    required Color statusColor,
    required bool isDark,
  }) {
    final workedText = _formatDurationHM(workedDuration);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                '$workedText / $targetHoursStr worked • $progressPercent%',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              shiftEndStr,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white54 : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: progressRatio,
            minHeight: 5,
            backgroundColor: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06),
            valueColor: AlwaysStoppedAnimation<Color>(statusColor),
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required bool isClockedIn,
    required bool isClockedOut,
    required bool isOnBreak,
    required bool isHoliday,
    required bool isWeekoff,
    required bool isBusy,
    required bool isDark,
  }) {
    String label = 'Clock In';
    IconData icon = LucideIcons.logIn;
    Color buttonColor = const Color(0xFF10B981);
    VoidCallback? onPressed;

    if (isBusy) {
      onPressed = null;
    } else if (isClockedOut) {
      label = 'Resume Shift';
      icon = LucideIcons.play;
      buttonColor = const Color(0xFF10B981);
      onPressed = _handleClockIn;
    } else if (isHoliday || isWeekoff) {
      label = 'Off Day';
      icon = LucideIcons.calendar;
      buttonColor = const Color(0xFF64748B);
      onPressed = null;
    } else if (isOnBreak) {
      label = 'Resume Work';
      icon = LucideIcons.play;
      buttonColor = const Color(0xFF10B981);
      onPressed = _handleResumeWork;
    } else if (isClockedIn) {
      label = 'Take Break';
      icon = LucideIcons.coffee;
      buttonColor = const Color(0xFFF59E0B);
      onPressed = _handleTakeBreak;
    } else {
      label = 'Clock In';
      icon = LucideIcons.logIn;
      buttonColor = const Color(0xFF10B981);
      onPressed = _handleClockIn;
    }

    final isEnabled = onPressed != null;

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: label,
      child: Tooltip(
        message: label,
        waitDuration: const Duration(milliseconds: 400),
        child: SizedBox(
          height: 36,
          child: ElevatedButton.icon(
            onPressed: onPressed,
            icon: isBusy
                ? SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isEnabled ? Colors.white : Colors.white54,
                      ),
                    ),
                  )
                : Icon(icon, size: 14, color: Colors.white),
            label: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: buttonColor,
              disabledBackgroundColor:
                  buttonColor.withValues(alpha: isDark ? 0.3 : 0.4),
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleClockIn() async {
    if (_isActionInProgress) return;
    setState(() => _isActionInProgress = true);
    try {
      await ref.read(attendanceProvider.notifier).clockIn();
    } finally {
      if (mounted) setState(() => _isActionInProgress = false);
    }
  }

  Future<void> _handleTakeBreak() async {
    if (_isActionInProgress) return;
    setState(() => _isActionInProgress = true);
    try {
      await ref.read(attendanceProvider.notifier).startBreak();
    } finally {
      if (mounted) setState(() => _isActionInProgress = false);
    }
  }

  Future<void> _handleResumeWork() async {
    if (_isActionInProgress) return;
    setState(() => _isActionInProgress = true);
    try {
      await ref.read(attendanceProvider.notifier).endBreak();
    } finally {
      if (mounted) setState(() => _isActionInProgress = false);
    }
  }
}

