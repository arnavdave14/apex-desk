import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../providers/attendance_provider.dart';
import '../../theme/app_colors.dart';

const _kPrimary = Color(0xFF7C5CFF);
const _kSuccess = Color(0xFF10B981);
const _kWarning = Color(0xFFF59E0B);
const _kDanger = Color(0xFFEF4444);
const _kLeave = Color(0xFFA855F7);
const _kRadius = 24.0;

class TeamPresenceChart extends ConsumerStatefulWidget {
  final bool isDark;

  const TeamPresenceChart({super.key, required this.isDark});

  @override
  ConsumerState<TeamPresenceChart> createState() => _TeamPresenceChartState();
}

class _TeamPresenceChartState extends ConsumerState<TeamPresenceChart> {
  int? _hoveredIndex;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final kCard = isDark ? const Color(0xFF1E293B) : AppColors.cardLight;
    final kCardBorder = isDark
        ? const Color(0xFF334155)
        : const Color(0xFFE2E8F0);
    final kTextSecondary = isDark
        ? const Color(0xFF94A3B8)
        : AppColors.textSecondaryLight;
    final kTextPrimary = isDark ? Colors.white : AppColors.textPrimaryLight;

    final attendance = ref.watch(attendanceProvider);
    final summary = attendance.dashboardData?.monthlySummary;
    final int presentCount = summary?.presentCount ?? 0;
    final int lateCount = summary?.lateCount ?? 0;
    final int leaveCount = summary?.leaveCount ?? 0;
    final int absentCount = summary?.absentCount ?? 0;
    final double attendancePercentage = summary?.attendancePercentage ?? 0.0;
    final attPctStr =
        '${attendancePercentage.toStringAsFixed(attendancePercentage.truncateToDouble() == attendancePercentage ? 0 : 1)}%';

    final totalValues = presentCount + lateCount + leaveCount + absentCount;
    final values = totalValues > 0
        ? [
            presentCount.toDouble(),
            lateCount.toDouble(),
            leaveCount.toDouble(),
            absentCount.toDouble(),
          ]
        : [0.0, 0.0, 0.0, 1.0];

    final selectedMonth = attendance.selectedMonth;
    final now = DateTime.now();
    final isCurrentMonth =
        selectedMonth.year == now.year && selectedMonth.month == now.month;
    final formattedMonth = DateFormat('MMM yyyy').format(selectedMonth);

    // Insights
    final avgHours = summary?.avgWorkingHoursStr ?? '--';
    final overtime = summary?.overtimeDurationStr ?? '--';
    final scheduledDays = summary?.scheduledWorkingDays ?? 0;
    final effectiveDays = summary?.effectiveWorkingDays ?? (presentCount + lateCount);

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(_kRadius),
        border: Border.all(color: kCardBorder.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.25)
                : Colors.black.withValues(alpha: 0.04),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ─── Header: Title & Interactive Month Switcher ──────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _kPrimary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        LucideIcons.pieChart,
                        color: _kPrimary,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'My Attendance Overview',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                              color: kTextPrimary,
                              letterSpacing: -0.2,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            scheduledDays > 0
                                ? '$effectiveDays of $scheduledDays working days logged'
                                : 'Monthly attendance breakdown',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: kTextSecondary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Interactive Month Switcher
              Container(
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF0F172A).withValues(alpha: 0.6)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: kCardBorder.withValues(alpha: 0.6)),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        final prevMonth = DateTime(
                          selectedMonth.year,
                          selectedMonth.month - 1,
                          1,
                        );
                        ref.read(attendanceProvider.notifier).setMonth(prevMonth);
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          LucideIcons.chevronLeft,
                          size: 16,
                          color: kTextSecondary,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        formattedMonth,
                        style: TextStyle(
                          color: _kPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: isCurrentMonth
                          ? null
                          : () {
                              final nextMonth = DateTime(
                                selectedMonth.year,
                                selectedMonth.month + 1,
                                1,
                              );
                              ref.read(attendanceProvider.notifier).setMonth(nextMonth);
                            },
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          LucideIcons.chevronRight,
                          size: 16,
                          color: isCurrentMonth
                              ? kTextSecondary.withValues(alpha: 0.3)
                              : kTextSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 22),

          // ─── Main Content: Responsive Two-Column (Chart + Grid) ──────
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 380;

              final chartWidget = Center(
                child: SizedBox(
                  width: 155,
                  height: 155,
                  child: CustomPaint(
                    painter: _PremiumDonutPainter(
                      colors: const [_kSuccess, _kWarning, _kLeave, _kDanger],
                      values: values,
                      hoveredIndex: _hoveredIndex,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            attPctStr,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 27,
                              color: kTextPrimary,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: attendancePercentage >= 75
                                  ? _kSuccess.withValues(alpha: 0.12)
                                  : attendancePercentage >= 50
                                      ? _kWarning.withValues(alpha: 0.12)
                                      : _kDanger.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              attendancePercentage >= 75
                                  ? 'On Track'
                                  : attendancePercentage >= 50
                                      ? 'Moderate'
                                      : 'Attention',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: attendancePercentage >= 75
                                    ? _kSuccess
                                    : attendancePercentage >= 50
                                        ? _kWarning
                                        : _kDanger,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );

              final metricsGrid = Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _buildMetricTile(
                          icon: LucideIcons.circleCheck,
                          label: 'Present',
                          count: '$presentCount',
                          color: _kSuccess,
                          isDark: isDark,
                          kTextPrimary: kTextPrimary,
                          kTextSecondary: kTextSecondary,
                          onHover: (hovered) =>
                              setState(() => _hoveredIndex = hovered ? 0 : null),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildMetricTile(
                          icon: LucideIcons.clockAlert,
                          label: 'Late',
                          count: '$lateCount',
                          color: _kWarning,
                          isDark: isDark,
                          kTextPrimary: kTextPrimary,
                          kTextSecondary: kTextSecondary,
                          onHover: (hovered) =>
                              setState(() => _hoveredIndex = hovered ? 1 : null),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildMetricTile(
                          icon: LucideIcons.calendarOff,
                          label: 'Leave',
                          count: '$leaveCount',
                          color: _kLeave,
                          isDark: isDark,
                          kTextPrimary: kTextPrimary,
                          kTextSecondary: kTextSecondary,
                          onHover: (hovered) =>
                              setState(() => _hoveredIndex = hovered ? 2 : null),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildMetricTile(
                          icon: LucideIcons.circleX,
                          label: 'Absent',
                          count: '$absentCount',
                          color: _kDanger,
                          isDark: isDark,
                          kTextPrimary: kTextPrimary,
                          kTextSecondary: kTextSecondary,
                          onHover: (hovered) =>
                              setState(() => _hoveredIndex = hovered ? 3 : null),
                        ),
                      ),
                    ],
                  ),
                ],
              );

              if (isWide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(flex: 5, child: chartWidget),
                    const SizedBox(width: 20),
                    Expanded(flex: 7, child: metricsGrid),
                  ],
                );
              } else {
                return Column(
                  children: [
                    chartWidget,
                    const SizedBox(height: 20),
                    metricsGrid,
                  ],
                );
              }
            },
          ),

          const SizedBox(height: 20),

          // ─── Bottom Insights Strip ──────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0F172A).withValues(alpha: 0.5)
                  : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: kCardBorder.withValues(alpha: 0.5)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildInsightItem(
                  icon: LucideIcons.timer,
                  label: 'Avg Hours',
                  value: avgHours,
                  color: _kPrimary,
                  kTextPrimary: kTextPrimary,
                  kTextSecondary: kTextSecondary,
                ),
                Container(
                  height: 26,
                  width: 1,
                  color: kCardBorder.withValues(alpha: 0.6),
                ),
                _buildInsightItem(
                  icon: LucideIcons.zap,
                  label: 'Overtime',
                  value: overtime,
                  color: _kWarning,
                  kTextPrimary: kTextPrimary,
                  kTextSecondary: kTextSecondary,
                ),
                Container(
                  height: 26,
                  width: 1,
                  color: kCardBorder.withValues(alpha: 0.6),
                ),
                _buildInsightItem(
                  icon: LucideIcons.target,
                  label: 'Working Days',
                  value: scheduledDays > 0 ? '$effectiveDays/$scheduledDays' : '$totalValues Days',
                  color: _kSuccess,
                  kTextPrimary: kTextPrimary,
                  kTextSecondary: kTextSecondary,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricTile({
    required IconData icon,
    required String label,
    required String count,
    required Color color,
    required bool isDark,
    required Color kTextPrimary,
    required Color kTextSecondary,
    required ValueChanged<bool> onHover,
  }) {
    return MouseRegion(
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.08 : 0.06),
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 15, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    count,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: kTextPrimary,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: kTextSecondary,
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

  Widget _buildInsightItem({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required Color kTextPrimary,
    required Color kTextSecondary,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12,
                color: kTextPrimary,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 9.5,
                color: kTextSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PremiumDonutPainter extends CustomPainter {
  final List<Color> colors;
  final List<double> values;
  final int? hoveredIndex;

  _PremiumDonutPainter({
    required this.colors,
    required this.values,
    this.hoveredIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.reduce((a, b) => a + b);
    var startAngle = -pi / 2;

    final center = Offset(size.width / 2, size.height / 2);
    final baseStroke = 12.0;
    final radius = min(size.width / 2, size.height / 2) - baseStroke;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Track Background Circle
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = baseStroke
      ..color = const Color(0xFF94A3B8).withValues(alpha: 0.12);
    canvas.drawCircle(center, radius, trackPaint);

    if (total <= 0) return;

    for (int i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final sweepAngle = (values[i] / total) * 2 * pi;
      final isHovered = hoveredIndex == i;

      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isHovered ? baseStroke + 3.0 : baseStroke
        ..strokeCap = StrokeCap.round
        ..color = colors[i];

      // Draw segment with slight gap for sleek aesthetic
      final effectiveSweep = max(0.02, sweepAngle - 0.12);
      canvas.drawArc(rect, startAngle, effectiveSweep, false, paint);
      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant _PremiumDonutPainter oldDelegate) {
    return oldDelegate.hoveredIndex != hoveredIndex ||
        oldDelegate.values != values ||
        oldDelegate.colors != colors;
  }
}
