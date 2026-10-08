import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/projects_provider.dart';
import '../../providers/today_tasks_provider.dart';
import '../../theme/app_motion.dart';
import '../dashboard/premium_content_card.dart';

/// Employee Performance Summary Widget — Displays transparent, real productivity metrics
/// derived from Attendance, Task Completion, and Active Projects.
class EmployeePerformanceSummaryWidget extends ConsumerStatefulWidget {
  const EmployeePerformanceSummaryWidget({super.key});

  @override
  ConsumerState<EmployeePerformanceSummaryWidget> createState() =>
      _EmployeePerformanceSummaryWidgetState();
}

class _EmployeePerformanceSummaryWidgetState
    extends ConsumerState<EmployeePerformanceSummaryWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: AppMotion.progress,
    )..forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  _BadgeData _getBadgeData(double? scorePct, bool isLoading) {
    if (isLoading) {
      return const _BadgeData(
        label: 'Loading...',
        colors: [Color(0xFF64748B), Color(0xFF94A3B8)],
      );
    }
    if (scorePct == null) {
      return const _BadgeData(
        label: 'No Data',
        colors: [Color(0xFF64748B), Color(0xFF94A3B8)],
      );
    }
    if (scorePct >= 90) {
      return const _BadgeData(
        label: 'Excellent',
        colors: [Color(0xFF10B981), Color(0xFF34D399)],
      );
    }
    if (scorePct >= 75) {
      return const _BadgeData(
        label: 'Good',
        colors: [Color(0xFF3B82F6), Color(0xFF60A5FA)],
      );
    }
    if (scorePct >= 50) {
      return const _BadgeData(
        label: 'Average',
        colors: [Color(0xFFF59E0B), Color(0xFFFBBF24)],
      );
    }
    return const _BadgeData(
      label: 'Needs Focus',
      colors: [Color(0xFFEF4444), Color(0xFFF87171)],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // ── Riverpod Subscriptions ──────────────────────────────────────
    final attendanceState = ref.watch(attendanceProvider);
    final todayTasks = ref.watch(todayTasksProvider);
    final employeeProjects = ref.watch(employeeProjectsProvider);

    // ── Metric Computations ──────────────────────────────────────────
    final monthlySummary = attendanceState.dashboardData?.monthlySummary;
    final weeklyAnalytics = attendanceState.dashboardData?.weeklyAnalytics;

    // 1. Attendance Rate
    final bool hasAttendanceData = monthlySummary != null &&
        (monthlySummary.scheduledWorkingDays > 0 ||
            monthlySummary.presentCount > 0);
    final double? attendancePct = hasAttendanceData
        ? monthlySummary.attendancePercentage.clamp(0.0, 100.0)
        : null;

    // 2. Task Completion Rate (Active Selected Work Date Tasks)
    final int totalTasks = todayTasks.length;
    final int completedTasks = todayTasks.where((t) => t.isCompleted).length;
    final bool hasTaskData = totalTasks > 0;
    final double? taskCompletionPct = hasTaskData
        ? ((completedTasks / totalTasks) * 100.0).clamp(0.0, 100.0)
        : null;

    // 3. Weekly Attendance Rate
    final double? weeklyAttendancePct =
        (weeklyAnalytics != null && weeklyAnalytics.days.isNotEmpty)
            ? weeklyAnalytics.attendancePercentage.clamp(0.0, 100.0)
            : null;

    // 4. Overall Derived Summary Score
    double? overallScorePct;
    if (attendancePct != null && taskCompletionPct != null) {
      overallScorePct = (attendancePct + taskCompletionPct) / 2.0;
    } else if (attendancePct != null) {
      overallScorePct = attendancePct;
    } else if (taskCompletionPct != null) {
      overallScorePct = taskCompletionPct;
    }

    final double overallScoreFactor = (overallScorePct != null)
        ? (overallScorePct / 100.0).clamp(0.0, 1.0)
        : 0.0;
    final int overallDisplayPct =
        (overallScorePct != null) ? overallScorePct.round() : 0;

    final badge = _getBadgeData(overallScorePct, attendanceState.isLoading);

    final metrics = [
      _MetricData(
        label: 'Monthly Attendance',
        pct: attendancePct != null
            ? (attendancePct / 100.0).clamp(0.0, 1.0)
            : 0.0,
        value: attendancePct != null ? '${attendancePct.round()}%' : 'N/A',
        color: const Color(0xFF10B981),
      ),
      _MetricData(
        label: 'Today Task Completion',
        pct: taskCompletionPct != null
            ? (taskCompletionPct / 100.0).clamp(0.0, 1.0)
            : 0.0,
        value: hasTaskData && taskCompletionPct != null
            ? '$completedTasks/$totalTasks (${taskCompletionPct.round()}%)'
            : 'No tasks',
        color: const Color(0xFF6366F1),
      ),
      _MetricData(
        label: 'Weekly Attendance',
        pct: weeklyAttendancePct != null
            ? (weeklyAttendancePct / 100.0).clamp(0.0, 1.0)
            : 0.0,
        value: weeklyAttendancePct != null
            ? '${weeklyAttendancePct.round()}%'
            : 'N/A',
        color: const Color(0xFF8B5CF6),
      ),
    ];

    final int activeProjectsCount = employeeProjects
        .where((p) =>
            p.status.toLowerCase() != 'done' &&
            p.status.toLowerCase() != 'completed')
        .length;

    final String presentDaysStr = (monthlySummary != null &&
            monthlySummary.scheduledWorkingDays > 0)
        ? '${monthlySummary.presentCount}/${monthlySummary.scheduledWorkingDays} Days'
        : (monthlySummary != null
            ? '${monthlySummary.presentCount} Days'
            : 'N/A');

    final String avgHoursStr = monthlySummary?.avgWorkingHoursStr ?? '--';

    final stats = [
      _StatData(
        icon: LucideIcons.briefcase,
        label: 'Active Projects',
        value: '$activeProjectsCount Active',
        accent: const Color(0xFF6366F1),
      ),
      _StatData(
        icon: LucideIcons.calendarCheck,
        label: 'Present Days',
        value: presentDaysStr,
        accent: const Color(0xFFF59E0B),
      ),
      _StatData(
        icon: LucideIcons.clock,
        label: 'Avg. Daily Hours',
        value: avgHoursStr,
        accent: const Color(0xFF10B981),
      ),
    ];

    return SizedBox(
      height: 340,
      child: PremiumContentCard(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ─────────────────────────────────────────────────
            PremiumCardHeader(
              icon: const Icon(
                LucideIcons.trendingUp,
                color: Color(0xFF10B981),
                size: 16,
              ),
              title: 'Performance Summary',
              iconBackgroundColor: const Color(
                0xFF10B981,
              ).withValues(alpha: 0.12),
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: badge.colors,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.trophy,
                        size: 10, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(
                      badge.label,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // ── Score + Metrics Row ────────────────────────────────────
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Overall Score Column
                  _OverallScoreSection(
                    animCtrl: _animCtrl,
                    overallPct: overallDisplayPct,
                    overallScore: overallScoreFactor,
                    hasData: overallScorePct != null,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 16),
                  // Metrics Breakdown
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: metrics
                          .map(
                            (m) => _MetricRow(
                              data: m,
                              isDark: isDark,
                              animCtrl: _animCtrl,
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // ── Bottom Stat Cards ──────────────────────────────────────
            Row(
              children: stats.expand((s) sync* {
                yield Expanded(
                  child: _StatCard(data: s, isDark: isDark),
                );
                if (s != stats.last) yield const SizedBox(width: 8);
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _BadgeData {
  final String label;
  final List<Color> colors;
  const _BadgeData({required this.label, required this.colors});
}

class _OverallScoreSection extends StatelessWidget {
  final AnimationController animCtrl;
  final int overallPct;
  final double overallScore;
  final bool hasData;
  final bool isDark;

  const _OverallScoreSection({
    required this.animCtrl,
    required this.overallPct,
    required this.overallScore,
    required this.hasData,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 76,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 72,
            height: 72,
            child: AnimatedBuilder(
              animation: CurvedAnimation(
                parent: animCtrl,
                curve: Curves.easeOutCubic,
              ),
              builder: (context, _) {
                final animValue = animCtrl.value * overallScore;
                final displayPct = (animCtrl.value * overallPct).round();
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: hasData ? animValue : 0.0,
                      strokeWidth: 7,
                      strokeCap: StrokeCap.round,
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Color(0xFF10B981),
                      ),
                    ),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          hasData ? '$displayPct%' : 'N/A',
                          style: TextStyle(
                            fontSize: hasData ? 16 : 14,
                            fontWeight: FontWeight.w800,
                            color:
                                isDark ? Colors.white : const Color(0xFF0F172A),
                            height: 1.0,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          'Score',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white38 : Colors.black38,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Overall',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white70 : const Color(0xFF374151),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Summary',
            style: TextStyle(
              fontSize: 9,
              color: isDark ? Colors.white38 : Colors.black45,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricData {
  final String label;
  final double pct;
  final String value;
  final Color color;

  const _MetricData({
    required this.label,
    required this.pct,
    required this.value,
    required this.color,
  });
}

class _MetricRow extends StatelessWidget {
  final _MetricData data;
  final bool isDark;
  final AnimationController animCtrl;

  const _MetricRow({
    required this.data,
    required this.isDark,
    required this.animCtrl,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              data.label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
            Text(
              data.value,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: data.color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        AnimatedBuilder(
          animation: CurvedAnimation(
            parent: animCtrl,
            curve: Curves.easeOutCubic,
          ),
          builder: (context, _) {
            return ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: SizedBox(
                height: 6,
                child: Stack(
                  children: [
                    Container(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.07)
                          : Colors.black.withValues(alpha: 0.06),
                    ),
                    FractionallySizedBox(
                      widthFactor: (animCtrl.value * data.pct).clamp(0.0, 1.0),
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              data.color,
                              data.color.withValues(alpha: 0.7),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _StatData {
  final IconData icon;
  final String label;
  final String value;
  final Color accent;

  const _StatData({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
  });
}

class _StatCard extends StatefulWidget {
  final _StatData data;
  final bool isDark;
  const _StatCard({required this.data, required this.isDark});

  @override
  State<_StatCard> createState() => _StatCardState();
}

class _StatCardState extends State<_StatCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final isDark = widget.isDark;
    return MouseRegion(
      onEnter: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_hovered) setState(() => _hovered = true);
        });
      },
      onExit: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _hovered) setState(() => _hovered = false);
        });
      },
      cursor: SystemMouseCursors.basic,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: _hovered
              ? d.accent.withValues(alpha: isDark ? 0.12 : 0.07)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.black.withValues(alpha: 0.03)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color:
                _hovered ? d.accent.withValues(alpha: 0.3) : Colors.transparent,
            width: 1.1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: d.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(d.icon, size: 12, color: d.accent),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d.label,
                    style: TextStyle(
                      fontSize: 9,
                      color: isDark ? Colors.white38 : Colors.black38,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    d.value,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : const Color(0xFF1E293B),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
