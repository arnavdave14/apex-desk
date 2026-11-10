import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';

import '../../providers/attendance_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/network_presence_provider.dart';
import '../../services/network_presence_service.dart';
import '../../animations/hover_scale_wrapper.dart';
import '../premium/toast_service.dart';

// ─── Design Constants ──────────────────────────────────────────────────────────
const _kPrimary = Color(0xFF7C5CFF);
const _kSuccess = Color(0xFF10B981);
const _kDanger = Color(0xFFEF4444);
const _kWarning = Color(0xFFF59E0B);

class AttendanceHeroBanner extends ConsumerStatefulWidget {
  final bool isDark;

  const AttendanceHeroBanner({super.key, required this.isDark});

  @override
  ConsumerState<AttendanceHeroBanner> createState() => _AttendanceHeroBannerState();
}

class _AttendanceHeroBannerState extends ConsumerState<AttendanceHeroBanner> {
  String? _manualOverrideWorkMode;
  Timer? _midnightWatcherTimer;

  @override
  void initState() {
    super.initState();
    _startMidnightWatcher();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(attendanceProvider.notifier).refreshDashboard();
      }
    });
  }

  void _startMidnightWatcher() {
    _midnightWatcherTimer?.cancel();
    _midnightWatcherTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) {
        final now = DateTime.now();
        final todayStr = DateFormat('yyyy-MM-dd').format(now);
        final loadedDate = ref.read(attendanceProvider).dashboardData?.todayState.todayDate;
        if (loadedDate != null && loadedDate.isNotEmpty && loadedDate != todayStr) {
          debugPrint("[AttendanceHeroBanner] Midnight day change detected ($loadedDate -> $todayStr). Refreshing dashboard.");
          ref.read(attendanceProvider.notifier).refreshDashboard();
          setState(() {});
        }
      }
    });
  }

  @override
  void dispose() {
    _midnightWatcherTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final attendance = ref.watch(attendanceProvider);
    final ts = attendance.dashboardData?.todayState;
    final now = DateTime.now();
    final todayStr = DateFormat('yyyy-MM-dd').format(now);
    final isStaleTodayState = ts != null && ts.todayDate.isNotEmpty && ts.todayDate != todayStr;

    final isClockedIn = isStaleTodayState
        ? false
        : (ts != null
            ? ts.isClockedIn
            : (attendance.clockInTime != null && attendance.clockOutTime == null));

    final isClockedOut = isStaleTodayState
        ? false
        : (ts != null
            ? (ts.isClockedOut && !ts.isClockedIn)
            : (attendance.clockOutTime != null));

    final canResumeDay = isStaleTodayState
        ? false
        : (ts != null
            ? (ts.canResumeDay && !ts.isClockedIn)
            : (attendance.canResumeDay || (isClockedOut && !attendance.isLoading)));

    final presenceAsync = ref.watch(networkPresenceProvider);
    final presence = presenceAsync.asData?.value;

    String autoDetectedMode = 'OFFICE';
    if (presence != null) {
      if (presence.status == PresenceStatus.remoteWfh) {
        autoDetectedMode = 'WFH';
      } else if (presence.status == PresenceStatus.inOffice) {
        autoDetectedMode = 'OFFICE';
      }
    }

    final effectivePrePunchMode = _manualOverrideWorkMode ?? autoDetectedMode;
    final activeWorkMode = isClockedIn ? attendance.workMode : effectivePrePunchMode;

    final profile = ref.watch(employeeProfileProvider);
    final currentUser = ref.watch(currentUserProvider).asData?.value;
    final screenW = MediaQuery.of(context).size.width;
    final isWide = screenW >= 900;

    final greeting = now.hour < 12
        ? 'Good Morning'
        : now.hour < 17
            ? 'Good Afternoon'
            : 'Good Evening';
    final dynamicName = (currentUser != null && currentUser.name.trim().isNotEmpty)
        ? currentUser.name.trim()
        : profile.name;
    final firstName = dynamicName.isNotEmpty ? dynamicName.split(' ').first : 'Employee';
    final todayFormatted = DateFormat('EEEE, d MMMM y').format(now);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 24 : 16,
        vertical: isWide ? 16 : 14,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: widget.isDark ? null : Colors.white,
        gradient: widget.isDark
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
          color: widget.isDark
              ? _kPrimary.withValues(alpha: 0.18)
              : Colors.black.withValues(alpha: 0.08),
        ),
        boxShadow: [
          BoxShadow(
            color: widget.isDark
                ? _kPrimary.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.04),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: Greetings & Badges & Date
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    Text(
                      '$greeting, $firstName 👋',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: widget.isDark ? Colors.white : const Color(0xFF0F172A),
                        letterSpacing: -0.3,
                      ),
                    ),
                    Text(
                      '•',
                      style: TextStyle(
                        color: widget.isDark ? const Color(0xFF64748B) : Colors.grey.shade400,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      'Attendance',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                    _StatusBadge(
                      isClockedIn: isClockedIn,
                      isOnBreak: attendance.isOnBreak,
                      isClockedOut: isClockedOut,
                      canResumeDay: canResumeDay,
                      breakType: attendance.currentBreakType,
                      isDark: widget.isDark,
                    ),
                    _WorkModeBadge(
                      mode: activeWorkMode,
                      isDark: widget.isDark,
                      isClockedIn: isClockedIn,
                      presence: presence,
                      isManualOverride: _manualOverrideWorkMode != null,
                      onTapBadge: () {
                        _showNetworkPresenceDialog(
                          context,
                          presence,
                          activeWorkMode,
                          isClockedIn,
                          _manualOverrideWorkMode != null,
                        );
                      },
                    ),
                    if (isClockedIn && presence != null)
                      _LiveNetworkPill(
                        presence: presence,
                        isDark: widget.isDark,
                        onTap: () {
                          _showNetworkPresenceDialog(
                            context,
                            presence,
                            activeWorkMode,
                            isClockedIn,
                            _manualOverrideWorkMode != null,
                          );
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: widget.isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: widget.isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.04),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.calendar, size: 12, color: _kPrimary),
                    const SizedBox(width: 6),
                    Text(
                      todayFormatted,
                      style: TextStyle(
                        color: widget.isDark ? Colors.white70 : const Color(0xFF334155),
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Middle: Live Target & Timer Command Widget
          _LiveTargetTimerBar(
            isDark: widget.isDark,
            isClockedIn: isClockedIn,
            isClockedOut: isClockedOut,
            canResumeDay: canResumeDay,
          ),

          const SizedBox(height: 12),

          // Bottom: Action Command Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Summary note / punch timestamp
              Flexible(
                child: Text(
                  _getPunchStatusText(attendance, isClockedIn, isClockedOut),
                  style: TextStyle(
                    color: widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 16),
              // Main Command Buttons
              _buildActionButtons(
                context,
                ref,
                attendance,
                isClockedIn,
                isClockedOut,
                canResumeDay,
                activeWorkMode,
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _getPunchStatusText(AttendanceState attendance, bool isClockedIn, bool isClockedOut) {
    if (attendance.isOnBreak) {
      return 'Break in progress (${attendance.currentBreakType ?? "GENERAL"}) — Work timer paused';
    }
    if (isClockedIn) {
      final punchIn = attendance.dashboardData?.todayState.punchIn ?? '--:--';
      final sessions = attendance.sessionsCount;
      return 'Clocked in at $punchIn (${sessions > 0 ? sessions : 1} active session)';
    }
    if (isClockedOut) {
      final punchOut = attendance.dashboardData?.todayState.punchOut ?? '--:--';
      final canResume = attendance.dashboardData?.todayState.canResumeDay ?? true;
      if (!canResume) {
        return 'Shift completed for today (Clocked out at $punchOut). Great work!';
      }
      return 'Last clocked out at $punchOut. You can resume session anytime.';
    }
    return 'Ready to start your workday. Select mode and clock in.';
  }

  Widget _buildActionButtons(
    BuildContext context,
    WidgetRef ref,
    AttendanceState attendance,
    bool isClockedIn,
    bool isClockedOut,
    bool canResumeDay,
    String workMode,
  ) {
    final isDark = widget.isDark;

    if (!isClockedIn) {
      if (canResumeDay && isClockedOut) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            HoverScaleWrapper(
              onTap: attendance.isLoading
                  ? null
                  : () async {
                      final error = await ref.read(attendanceProvider.notifier).clockIn(workMode);
                      if (error != null && context.mounted) {
                        ToastService.error(
                          context,
                          error,
                          title: 'Clock In Failed',
                          source: 'Attendance',
                        );
                      }
                    },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF064E3B).withValues(alpha: 0.4)
                      : const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF10B981).withValues(alpha: 0.5)
                        : const Color(0xFFA7F3D0),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (attendance.isLoading)
                      SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                        ),
                      )
                    else
                      Icon(
                        workMode == 'WFH' ? LucideIcons.home : LucideIcons.play,
                        color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                        size: 13,
                      ),
                    const SizedBox(width: 6),
                    Text(
                      workMode == 'WFH' ? 'Resume Session (WFH)' : 'Resume Session',
                      style: TextStyle(
                        color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      }

      if (isClockedOut && !canResumeDay) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.circleCheck,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                size: 13,
              ),
              const SizedBox(width: 6),
              Text(
                'Shift Finished for Today',
                style: TextStyle(
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        );
      }

      // Fresh Clock In
      return HoverScaleWrapper(
        onTap: attendance.isLoading
            ? null
            : () async {
                final error = await ref.read(attendanceProvider.notifier).clockIn(workMode);
                if (error != null && context.mounted) {
                  ToastService.error(
                    context,
                    error,
                    title: 'Clock In Failed',
                    source: 'Attendance',
                  );
                }
              },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF312E81).withValues(alpha: 0.45)
                : const Color(0xFFEEF2FF),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF6366F1).withValues(alpha: 0.5)
                  : const Color(0xFFC7D2FE),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (attendance.isLoading)
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: isDark ? const Color(0xFFA5B4FC) : const Color(0xFF4338CA),
                  ),
                )
              else
                Icon(
                  workMode == 'WFH' ? LucideIcons.home : LucideIcons.logIn,
                  color: isDark ? const Color(0xFFA5B4FC) : const Color(0xFF4338CA),
                  size: 13,
                ),
              const SizedBox(width: 6),
              Text(
                'Clock In ($workMode)',
                style: TextStyle(
                  color: isDark ? const Color(0xFFA5B4FC) : const Color(0xFF4338CA),
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Is Clocked In: Show Break & Clock Out
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (attendance.isOnBreak)
          HoverScaleWrapper(
            onTap: attendance.isLoading
                ? null
                : () async {
                    final error = await ref.read(attendanceProvider.notifier).endBreak();
                    if (error != null && context.mounted) {
                      ToastService.error(
                        context,
                        error,
                        title: 'Break Action Failed',
                        source: 'Attendance',
                      );
                    }
                  },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF064E3B).withValues(alpha: 0.4)
                    : const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF10B981).withValues(alpha: 0.5)
                      : const Color(0xFFA7F3D0),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.play,
                    color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                    size: 13,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Resume',
                    style: TextStyle(
                      color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          HoverScaleWrapper(
            onTap: attendance.isLoading ? null : () => _showBreakDialog(context, ref),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF78350F).withValues(alpha: 0.4)
                    : const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFFF59E0B).withValues(alpha: 0.5)
                      : const Color(0xFFFDE68A),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.coffee,
                    color: isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
                    size: 13,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Break',
                    style: TextStyle(
                      color: isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(width: 8),
        HoverScaleWrapper(
          onTap: attendance.isLoading ? null : () => _showClockOutDialog(context, ref, attendance),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF7F1D1D).withValues(alpha: 0.4)
                  : const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark
                    ? const Color(0xFFEF4444).withValues(alpha: 0.5)
                    : const Color(0xFFFECACA),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.logOut,
                  color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                  size: 13,
                ),
                const SizedBox(width: 5),
                Text(
                  'Clock Out',
                  style: TextStyle(
                    color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showBreakDialog(BuildContext context, WidgetRef ref) async {
    await showDialog(
      context: context,
      builder: (dialogCtx) => SimpleDialog(
        title: const Row(
          children: [
            Icon(LucideIcons.coffee, color: _kWarning, size: 20),
            SizedBox(width: 8),
            Text('Take a Break'),
          ],
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        children: [
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              ref.read(attendanceProvider.notifier).startBreak('LUNCH');
            },
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(LucideIcons.utensils, color: _kPrimary, size: 18),
                  SizedBox(width: 12),
                  Text('Lunch Break (Max 45m)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                ],
              ),
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              ref.read(attendanceProvider.notifier).startBreak('TEA');
            },
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(LucideIcons.coffee, color: _kWarning, size: 18),
                  SizedBox(width: 12),
                  Text('Tea / Refreshment Break', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                ],
              ),
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              ref.read(attendanceProvider.notifier).startBreak('GENERAL');
            },
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(LucideIcons.timer, color: _kSuccess, size: 18),
                  SizedBox(width: 12),
                  Text('General / Other Break', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showClockOutDialog(BuildContext context, WidgetRef ref, AttendanceState state) async {
    final summaryController = TextEditingController();
    final remainingSec = state.liveRemainingSeconds;
    final isEarly = remainingSec > 0;
    final isWfh = state.workMode == 'WFH';
    final notifier = ref.read(attendanceProvider.notifier);

    await showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(
              isEarly ? LucideIcons.triangleAlert : LucideIcons.circleCheck,
              color: isEarly ? _kWarning : _kSuccess,
              size: 22,
            ),
            const SizedBox(width: 8),
            Text(isEarly ? 'Target Not Completed' : 'Shift Completed 🎉'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (isEarly ? _kWarning : _kSuccess).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (isEarly ? _kWarning : _kSuccess).withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Worked: ${notifier.currentDuration}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isEarly
                                ? 'Remaining: ${notifier.remainingDurationStr}'
                                : 'Full Day Target Reached (${state.targetHours}h)',
                            style: TextStyle(
                              color: isEarly ? _kWarning : _kSuccess,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Text(
                    "Daily Work Summary (Aaj kya-kya kaam kiya?):",
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  if (isWfh)
                    const Text(' *', style: TextStyle(color: _kDanger, fontWeight: FontWeight.bold, fontSize: 14)),
                  if (!isWfh)
                    const Text(' (Optional)', style: TextStyle(color: Colors.grey, fontSize: 11)),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: summaryController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: '• Client quotation PDF banayi\n• Admin dashboard bug fix kiya',
                  hintStyle: TextStyle(fontSize: 12, color: Colors.grey.withValues(alpha: 0.7)),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  contentPadding: const EdgeInsets.all(10),
                ),
              ),
              if (isWfh) ...[
                const SizedBox(height: 4),
                const Text(
                  'WFH policy requires a brief summary of completed tasks before clocking out.',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: isEarly ? _kWarning : _kPrimary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              final summary = summaryController.text.trim();
              if (isWfh && summary.length < 5) {
                ToastService.warning(
                  context,
                  'Please provide your Daily Work Summary before clocking out from WFH.',
                  title: 'Summary Required',
                  source: 'Attendance',
                );
                return;
              }
              Navigator.of(dialogCtx).pop();
              final error = await ref.read(attendanceProvider.notifier).clockOut(
                summary.isNotEmpty ? summary : null,
              );
              if (error != null && context.mounted) {
                ToastService.error(
                  context,
                  error,
                  title: 'Clock Out Failed',
                  source: 'Attendance',
                );
              }
            },
            child: Text(isEarly ? 'Clock Out Anyway' : 'Clock Out'),
          ),
        ],
      ),
    );
  }

  Future<void> _showNetworkPresenceDialog(
    BuildContext context,
    PresenceResult? presence,
    String currentMode,
    bool isClockedIn,
    bool isManualOverride,
  ) async {
    final isDark = widget.isDark;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              presence?.isOffice == true ? LucideIcons.wifi : LucideIcons.network,
              color: presence?.isOffice == true
                  ? const Color(0xFF10B981)
                  : const Color(0xFF3B82F6),
              size: 20,
            ),
            const SizedBox(width: 8),
            const Text(
              'Network & Work Mode',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: presence?.isOffice == true
                              ? const Color(0xFF10B981)
                              : const Color(0xFFF59E0B),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        presence?.isOffice == true
                            ? 'Office Network Verified'
                            : 'Remote / Foreign Wi-Fi Detected',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    presence?.message ?? 'Detecting active network interface...',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white70 : Colors.grey.shade700,
                    ),
                  ),
                  if (presence?.detectedSsid != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Connected Wi-Fi: ${presence!.detectedSsid}',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white60 : Colors.grey.shade600,
                      ),
                    ),
                  ],
                  if (presence?.detectedIp != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Local IP: ${presence!.detectedIp}',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white60 : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              isClockedIn
                  ? 'Current Active Session: $currentMode Mode'
                  : (isManualOverride
                      ? 'Selected Mode: $currentMode (Manual Override)'
                      : 'Auto-Detected Mode: $currentMode'),
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Text(
              isClockedIn
                  ? 'You are currently clocked in. If you changed your Wi-Fi or moved to WFH, you can switch your active session mode.'
                  : 'Mode is automatically chosen based on whether your system is connected to Office Wi-Fi or a remote network.',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white60 : Colors.grey.shade600,
              ),
            ),
          ],
        ),
        actions: [
          if (!isClockedIn && isManualOverride)
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                setState(() {
                  _manualOverrideWorkMode = null;
                });
              },
              child: const Text('Reset to Auto-Detect'),
            ),
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              final targetMode = currentMode == 'OFFICE' ? 'WFH' : 'OFFICE';
              if (isClockedIn) {
                ref.read(attendanceProvider.notifier).setWorkMode(targetMode);
              } else {
                setState(() {
                  _manualOverrideWorkMode = targetMode;
                });
              }
            },
            child: Text(
              currentMode == 'OFFICE'
                  ? 'Switch to WFH Mode'
                  : 'Switch to Office Mode',
              style: TextStyle(
                color: currentMode == 'OFFICE'
                    ? const Color(0xFF3B82F6)
                    : const Color(0xFF10B981),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final bool isClockedIn;
  final bool isOnBreak;
  final bool isClockedOut;
  final bool canResumeDay;
  final String? breakType;
  final bool isDark;

  const _StatusBadge({
    required this.isClockedIn,
    required this.isOnBreak,
    required this.isClockedOut,
    required this.canResumeDay,
    this.breakType,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    Color color = _kWarning;
    String label = '● Not Clocked In';

    if (isOnBreak) {
      color = _kWarning;
      label = '⏸ On Break (${breakType ?? "GENERAL"})';
    } else if (isClockedIn) {
      color = _kSuccess;
      label = '● Clocked In (Active)';
    } else if (isClockedOut) {
      color = const Color(0xFF3B82F6);
      label = canResumeDay ? '✔ Clocked Out (Can Resume)' : '✔ Day Completed';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 10.5,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class _WorkModeBadge extends StatelessWidget {
  final String mode;
  final bool isDark;
  final bool isClockedIn;
  final PresenceResult? presence;
  final bool isManualOverride;
  final VoidCallback onTapBadge;

  const _WorkModeBadge({
    required this.mode,
    required this.isDark,
    required this.isClockedIn,
    this.presence,
    required this.isManualOverride,
    required this.onTapBadge,
  });

  @override
  Widget build(BuildContext context) {
    final isOffice = mode == 'OFFICE';

    Color bg;
    Color border;
    Color text;
    IconData icon;
    String label;

    if (isOffice) {
      bg = isDark
          ? const Color(0xFF064E3B).withValues(alpha: 0.35)
          : const Color(0xFFECFDF5);
      border = isDark
          ? const Color(0xFF059669).withValues(alpha: 0.45)
          : const Color(0xFFA7F3D0);
      text = isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857);
      icon = LucideIcons.building2;
      label = isClockedIn
          ? '🏢 Office Mode'
          : (isManualOverride
              ? '🏢 Office (Override)'
              : (presence?.status == PresenceStatus.inOffice
                  ? '🟢 🏢 Office (Auto)'
                  : '🏢 Office Mode'));
    } else {
      bg = isDark
          ? const Color(0xFF1E3A8A).withValues(alpha: 0.35)
          : const Color(0xFFEFF6FF);
      border = isDark
          ? const Color(0xFF3B82F6).withValues(alpha: 0.45)
          : const Color(0xFFBFDBFE);
      text = isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8);
      icon = LucideIcons.home;
      label = isClockedIn
          ? '🏠 WFH Mode'
          : (isManualOverride
              ? '🏠 WFH (Override)'
              : (presence?.status == PresenceStatus.remoteWfh
                  ? '🏠 WFH (Remote)'
                  : '🏠 WFH Mode'));
    }

    return InkWell(
      onTap: onTapBadge,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11, color: text),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: text,
                fontWeight: FontWeight.w700,
                fontSize: 10.5,
              ),
            ),
            const SizedBox(width: 4),
            Icon(LucideIcons.chevronDown, size: 10, color: text.withValues(alpha: 0.7)),
          ],
        ),
      ),
    );
  }
}

class _LiveNetworkPill extends StatelessWidget {
  final PresenceResult? presence;
  final bool isDark;
  final VoidCallback onTap;

  const _LiveNetworkPill({
    required this.presence,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (presence == null) return const SizedBox.shrink();

    final isOffice = presence!.isOffice;
    final netName = presence!.detectedSsid ?? presence!.detectedIp ?? 'Network';

    final Color bg = isOffice
        ? (isDark ? const Color(0xFF064E3B).withValues(alpha: 0.3) : const Color(0xFFECFDF5))
        : (isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF1F5F9));

    final Color border = isOffice
        ? (isDark ? const Color(0xFF059669).withValues(alpha: 0.4) : const Color(0xFFA7F3D0))
        : (isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFE2E8F0));

    final Color text = isOffice
        ? (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857))
        : (isDark ? Colors.white70 : const Color(0xFF475569));

    final IconData icon = LucideIcons.wifi;

    final String label = isOffice
        ? '● Office Net'
        : 'Net: $netName';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11, color: text),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: text,
                fontWeight: FontWeight.w700,
                fontSize: 10.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveTargetTimerBar extends ConsumerWidget {
  final bool isDark;
  final bool isClockedIn;
  final bool isClockedOut;
  final bool canResumeDay;

  const _LiveTargetTimerBar({
    required this.isDark,
    required this.isClockedIn,
    required this.isClockedOut,
    required this.canResumeDay,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attendance = ref.watch(attendanceProvider);
    final notifier = ref.watch(attendanceProvider.notifier);

    final now = DateTime.now();
    final todayStr = DateFormat('yyyy-MM-dd').format(now);
    final ts = attendance.dashboardData?.todayState;
    final isStaleDate = ts != null && ts.todayDate.isNotEmpty && ts.todayDate != todayStr;
    final isNotStarted = isStaleDate || (!isClockedIn && !isClockedOut);

    final targetH = attendance.targetHours > 0 ? attendance.targetHours : 8.0;
    final targetHStr = '${targetH.toStringAsFixed(targetH.truncateToDouble() == targetH ? 0 : 1)}h 00m';

    final workedStr = isNotStarted ? '00h 00m 00s' : notifier.currentDuration;
    final remainingStr = isNotStarted
        ? '${targetH.toInt().toString().padLeft(2, '0')}h 00m 00s'
        : notifier.remainingDurationStr;
    final progress = isNotStarted ? 0.0 : notifier.targetProgressRatio;
    final estFinish = isNotStarted
        ? '--:--'
        : (attendance.dashboardData?.todayState.estimatedFinishTime ?? '--:--');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (attendance.isOnBreak) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: _kWarning.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _kWarning.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.pause, color: _kWarning, size: 13),
                  const SizedBox(width: 6),
                  Text(
                    'WORK PAUSED — Break: ${attendance.currentBreakType ?? "GENERAL"} (${notifier.currentBreakDurationStr})',
                    style: const TextStyle(
                      color: _kWarning,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    'Worked: ',
                    style: TextStyle(
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    workedStr,
                    style: TextStyle(
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    ' / $targetHStr',
                    style: TextStyle(
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    'Remaining: ',
                    style: TextStyle(
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    remainingStr,
                    style: TextStyle(
                      color: (attendance.liveRemainingSeconds == 0) ? _kSuccess : _kWarning,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: isDark ? Colors.black.withValues(alpha: 0.3) : const Color(0xFFE2E8F0),
              valueColor: AlwaysStoppedAnimation<Color>(
                (progress >= 1.0) ? _kSuccess : _kPrimary,
              ),
              minHeight: 4,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Target: $targetHStr (${(progress * 100).toInt()}%)',
                style: TextStyle(
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (estFinish.isNotEmpty && estFinish != '--:--')
                Text(
                  'Est. Completion: $estFinish',
                  style: const TextStyle(
                    color: _kPrimary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
