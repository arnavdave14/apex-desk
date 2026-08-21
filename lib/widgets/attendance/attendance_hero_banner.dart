import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';

import '../../providers/attendance_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/auth_provider.dart';
import '../../animations/hover_scale_wrapper.dart';

// ─── Design Constants ──────────────────────────────────────────────────────────
const _kPrimary = Color(0xFF7C5CFF);
const _kSuccess = Color(0xFF10B981);
const _kDanger = Color(0xFFEF4444);
const _kWarning = Color(0xFFF59E0B);
const _kRadius = 24.0;

class AttendanceHeroBanner extends ConsumerWidget {
  final bool isDark;

  const AttendanceHeroBanner({super.key, required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attendance = ref.watch(attendanceProvider);
    final isClockedOut = (attendance.dashboardData?.todayState.isClockedOut ?? false) ||
        attendance.clockOutTime != null;
    final isClockedIn = !isClockedOut &&
        ((attendance.dashboardData?.todayState.isClockedIn ?? false) ||
            attendance.clockInTime != null);
    final profile = ref.watch(employeeProfileProvider);
    final currentUser = ref.watch(currentUserProvider).asData?.value;
    final screenW = MediaQuery.of(context).size.width;
    final isWide = screenW >= 900;

    final now = DateTime.now();
    final greeting = now.hour < 12
        ? 'Good Morning'
        : now.hour < 17
        ? 'Good Afternoon'
        : 'Good Evening';
    final dynamicName = (currentUser != null && currentUser.name.trim().isNotEmpty)
        ? currentUser.name.trim()
        : profile.name;
    final firstName = dynamicName.isNotEmpty
        ? dynamicName.split(' ').first
        : 'Employee';
    final todayFormatted = DateFormat('EEEE, d MMMM y').format(now);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 40 : 24,
        vertical: isWide ? 36 : 24,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_kRadius),
        // 🟢 LIGHT MODE MEIN WHITE BACKGROUND WITH SHADOW, DARK MEIN GRADIENT
        color: isDark ? null : Colors.white,
        gradient: isDark
            ? const LinearGradient(
                colors: [
                  Color(0xFF1A1145),
                  Color(0xFF0F172A),
                  Color(0xFF0C1B33),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        border: Border.all(
          color: isDark
              ? _kPrimary.withValues(alpha: 0.18)
              : Colors.black.withValues(alpha: 0.08),
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? _kPrimary.withValues(alpha: 0.12)
                : Colors.black.withValues(alpha: 0.06),
            blurRadius: 32,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: isWide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: _buildLeftSection(
                    context,
                    greeting,
                    firstName,
                    todayFormatted,
                    isClockedIn,
                    attendance,
                    isDark,
                  ),
                ),
                const SizedBox(width: 32),
                _buildStatsRow(context, attendance, isClockedIn, isDark),
                const SizedBox(width: 32),
                _buildRightSection(
                  context,
                  ref,
                  isClockedIn,
                  attendance,
                  profile,
                  isDark,
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildLeftSection(
                  context,
                  greeting,
                  firstName,
                  todayFormatted,
                  isClockedIn,
                  attendance,
                  isDark,
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildStatsRow(context, attendance, isClockedIn, isDark),
                    _buildRightSection(
                      context,
                      ref,
                      isClockedIn,
                      attendance,
                      profile,
                      isDark,
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _buildLeftSection(
    BuildContext context,
    String greeting,
    String firstName,
    String todayFormatted,
    bool isClockedIn,
    AttendanceState attendance,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Status badge
        _PulseBadge(isClockedIn: isClockedIn, isDark: isDark),
        const SizedBox(height: 16),
        Text(
          '$greeting, $firstName 👋',
          style: TextStyle(
            fontSize: 14,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            fontWeight: FontWeight.w500,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Attendance & Time Tracking',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            letterSpacing: -0.5,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        _LiveWorkingSessionWidget(isDark: isDark),
      ],
    );
  }

  Widget _buildStatsRow(
    BuildContext context,
    AttendanceState attendance,
    bool isClockedIn,
    bool isDark,
  ) {
    final summary = attendance.dashboardData?.monthlySummary;
    final attPctStr = summary != null
        ? '${summary.attendancePercentage.toStringAsFixed(summary.attendancePercentage.truncateToDouble() == summary.attendancePercentage ? 0 : 1)}%'
        : '0%';
    final lateStr = summary != null ? '${summary.lateCount}' : '0';
    final otStr = summary != null ? summary.overtimeDurationStr : '0h 00m';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildInlineStat(
          LucideIcons.calendarCheck,
          'This Month',
          attPctStr,
          _kSuccess,
          isDark,
        ),
        const SizedBox(height: 12),
        _buildInlineStat(
          LucideIcons.clockAlert,
          'Late Arrivals',
          lateStr,
          _kWarning,
          isDark,
        ),
        const SizedBox(height: 12),
        _buildInlineStat(
          LucideIcons.timer,
          'Overtime',
          otStr,
          _kPrimary,
          isDark,
        ),
      ],
    );
  }

  Widget _buildInlineStat(
    IconData icon,
    String label,
    String value,
    Color color,
    bool isDark,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 14),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isDark
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF64748B),
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRightSection(
    BuildContext context,
    WidgetRef ref,
    bool isClockedIn,
    AttendanceState attendance,
    ProfileData profile,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Date chip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.15)
                  : Colors.black.withValues(alpha: 0.05),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.calendar, size: 14, color: _kPrimary),
              const SizedBox(width: 8),
              Text(
                DateFormat('d MMMM, y').format(DateTime.now()),
                style: TextStyle(
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Clock-In/Out and Break buttons
        if (!isClockedIn)
          _RippleClockButton(
            isClockedIn: false,
            isLoading: attendance.isLoading,
            onTap: () async {
              if (attendance.isLoading) return;
              final name = profile.name.isNotEmpty ? profile.name : 'Employee';
              final error = await ref.read(attendanceProvider.notifier).clockIn();
              if (error != null) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(error),
                      backgroundColor: _kDanger,
                    ),
                  );
                }
              } else {
                ref
                    .read(notificationProvider.notifier)
                    .addNotification(
                      AppNotification(
                        title: '$name clocked in',
                        message: '$name recorded attendance check-in.',
                        time: 'Just now',
                        icon: LucideIcons.logIn,
                        category: 'Attendance',
                      ),
                    );
              }
            },
          )
        else
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (attendance.isOnBreak)
                _SecondaryActionButton(
                  icon: LucideIcons.play,
                  label: 'Resume',
                  color: _kSuccess,
                  isLoading: attendance.isLoading,
                  isDark: isDark,
                  onTap: () {
                    ref.read(attendanceProvider.notifier).endBreak();
                    ref
                        .read(notificationProvider.notifier)
                        .addNotification(
                          AppNotification(
                            title: 'Resumed Work',
                            message:
                                'Ended break and resumed active working session.',
                            time: 'Just now',
                            icon: LucideIcons.play,
                            category: 'Attendance',
                          ),
                        );
                  },
                )
              else
                _SecondaryActionButton(
                  icon: LucideIcons.pause,
                  label: 'Break',
                  color: _kWarning,
                  isLoading: attendance.isLoading,
                  isDark: isDark,
                  onTap: () {
                    ref.read(attendanceProvider.notifier).startBreak();
                    ref
                        .read(notificationProvider.notifier)
                        .addNotification(
                          AppNotification(
                            title: 'On Break',
                            message:
                                'Paused working session and went on break.',
                            time: 'Just now',
                            icon: LucideIcons.pause,
                            category: 'Attendance',
                          ),
                        );
                  },
                ),
              const SizedBox(width: 12),
              _RippleClockButton(
                isClockedIn: true,
                isLoading: attendance.isLoading,
                onTap: () async {
                  if (attendance.isLoading) return;
                  final error = await ref.read(attendanceProvider.notifier).clockOut();
                  if (error != null) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(error),
                          backgroundColor: _kDanger,
                        ),
                      );
                    }
                  } else {
                    ref
                        .read(notificationProvider.notifier)
                        .addNotification(
                          AppNotification(
                            title: 'Clocked Out',
                            message: 'Completed work session.',
                            time: 'Just now',
                            icon: LucideIcons.logOut,
                            category: 'Attendance',
                          ),
                        );
                  }
                },
              ),
            ],
          ),

        if (isClockedIn && attendance.clockInTime != null) ...[
          const SizedBox(height: 8),
          Text(
            attendance.isOnBreak
                ? 'Currently on break since ${DateFormat('hh:mm a').format(attendance.breakStartTime ?? DateTime.now())}'
                : 'Clocked in at ${DateFormat('hh:mm a').format(attendance.clockInTime!)}',
            style: TextStyle(
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              fontSize: 11,
            ),
          ),
        ],
      ],
    );
  }
}

class _PulseBadge extends StatefulWidget {
  final bool isClockedIn;
  final bool isDark;

  const _PulseBadge({required this.isClockedIn, required this.isDark});

  @override
  State<_PulseBadge> createState() => _PulseBadgeState();
}

class _PulseBadgeState extends State<_PulseBadge>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scaleAnim;
  late Animation<double> _opacityAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
    _scaleAnim = Tween<double>(
      begin: 1.0,
      end: 1.6,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _opacityAnim = Tween<double>(
      begin: 0.4,
      end: 0.0,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.isClockedIn ? _kSuccess : _kWarning;
    final label = widget.isClockedIn ? '● Clocked In' : '○ Not Clocked In';

    return Stack(
      alignment: Alignment.centerLeft,
      children: [
        AnimatedBuilder(
          animation: _ctrl,
          builder: (context, child) => Transform.scale(
            scale: _scaleAnim.value,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: color.withValues(alpha: _opacityAnim.value),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RippleClockButton extends StatelessWidget {
  final bool isClockedIn;
  final bool isLoading;
  final VoidCallback onTap;

  const _RippleClockButton({
    required this.isClockedIn,
    required this.onTap,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final btnColor = isClockedIn ? _kDanger : _kPrimary;

    return HoverScaleWrapper(
      scaleOffset: 0.04,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 15),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isClockedIn
                ? [_kDanger, _kDanger.withValues(alpha: 0.8)]
                : [_kPrimary, const Color(0xFF9B7DFF)],
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: btnColor.withValues(alpha: 0.38),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoading)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            else
              Icon(
                isClockedIn ? LucideIcons.logOut : LucideIcons.logIn,
                color: Colors.white,
                size: 18,
              ),
            const SizedBox(width: 8),
            Text(
              isClockedIn ? 'Clock Out' : 'Clock In',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SecondaryActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool isLoading;
  final bool isDark;

  const _SecondaryActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.isLoading = false,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return HoverScaleWrapper(
      scaleOffset: 0.04,
      onTap: isLoading ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFF1F5F9),
          border: Border.all(color: color.withValues(alpha: 0.5)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoading)
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: color),
              )
            else
              Icon(icon, color: color, size: 18),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 14,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveWorkingSessionWidget extends ConsumerStatefulWidget {
  final bool isDark;

  const _LiveWorkingSessionWidget({required this.isDark});

  @override
  ConsumerState<_LiveWorkingSessionWidget> createState() =>
      _LiveWorkingSessionWidgetState();
}

class _LiveWorkingSessionWidgetState
    extends ConsumerState<_LiveWorkingSessionWidget> {
  late Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    return '${h.toString().padLeft(2, '0')}h ${m.toString().padLeft(2, '0')}m ${s.toString().padLeft(2, '0')}s';
  }

  @override
  Widget build(BuildContext context) {
    final attendance = ref.watch(attendanceProvider);
    final now = DateTime.now();
    final timeFormatted = DateFormat('hh:mm:ss a').format(now);
    final dateFormatted = DateFormat('EEEE, d MMMM y').format(now);

    final startStr = attendance.dashboardData?.officeSettings.workDayStart ?? "09:00";
    final endStr = attendance.dashboardData?.officeSettings.workDayEnd ?? "18:00";
    final startParts = startStr.split(':');
    final endParts = endStr.split(':');
    final startH = int.tryParse(startParts[0]) ?? 9;
    final startM = startParts.length > 1 ? (int.tryParse(startParts[1]) ?? 0) : 0;
    final endH = int.tryParse(endParts[0]) ?? 18;
    final endM = endParts.length > 1 ? (int.tryParse(endParts[1]) ?? 0) : 0;

    final officeStart = DateTime(now.year, now.month, now.day, startH, startM);
    final officeEnd = DateTime(now.year, now.month, now.day, endH, endM);

    Duration remaining = officeEnd.difference(now);
    if (remaining.isNegative) remaining = Duration.zero;
    if (now.isBefore(officeStart)) remaining = officeEnd.difference(officeStart);

    final totalOfficeDuration = max(1, officeEnd.difference(officeStart).inSeconds);
    final elapsedOfficeDuration = now.difference(officeStart).inSeconds;
    double progress = elapsedOfficeDuration / totalOfficeDuration;
    progress = progress.clamp(0.0, 1.0);

    final currentDuration = ref
        .read(attendanceProvider.notifier)
        .currentDuration;

    final formattedStart = DateFormat('hh:mm a').format(officeStart);
    final formattedEnd = DateFormat('hh:mm a').format(officeEnd);

    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        // 🟢 LIGHT MODE MEIN SOFT LIGHT-GREY CONTAINER WITH SOFT BORDER
        color: widget.isDark
            ? Colors.white.withValues(alpha: 0.06)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: widget.isDark
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      timeFormatted,
                      style: TextStyle(
                        color: widget.isDark
                            ? Colors.white
                            : const Color(0xFF0F172A),
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dateFormatted,
                      style: TextStyle(
                        color: widget.isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                        fontSize: 12,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      currentDuration,
                      style: const TextStyle(
                        color: Color(0xFF7C5CFF),
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Working Session',
                      style: TextStyle(
                        color: widget.isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                        fontSize: 12,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                formattedStart,
                style: TextStyle(
                  color: widget.isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                  fontSize: 11,
                ),
              ),
              Text(
                '${_formatDuration(remaining)} remaining',
                style: TextStyle(
                  color: _kWarning,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                formattedEnd,
                style: TextStyle(
                  color: widget.isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: widget.isDark
                  ? Colors.black.withValues(alpha: 0.3)
                  : const Color(0xFFE2E8F0),
              valueColor: const AlwaysStoppedAnimation<Color>(_kPrimary),
              minHeight: 6,
            ),
          ),
        ],
      ),
    );
  }
}
