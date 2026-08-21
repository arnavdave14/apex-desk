import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:math';

import '../../providers/attendance_provider.dart';

import '../../theme/app_colors.dart';

const _kPrimary = Color(0xFF7C5CFF);
const _kSuccess = Color(0xFF10B981);
const _kWarning = Color(0xFFF59E0B);
const _kDanger = Color(0xFFEF4444);
const _kLeave = Color(0xFFA855F7);
const _kRadius = 24.0;

class TeamPresenceChart extends ConsumerWidget {
  final bool isDark;

  const TeamPresenceChart({super.key, required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kCard = isDark ? const Color(0xFF1E293B) : AppColors.cardLight;
    final kCardBorder = isDark
        ? const Color(0xFF334155)
        : const Color(0xFFE2E8F0);
    final kTextSecondary = isDark
        ? const Color(0xFF94A3B8)
        : AppColors.textSecondaryLight;
    final kTextPrimary = isDark ? Colors.white : AppColors.textPrimaryLight;

    final history = ref.watch(attendanceProvider).history;
    final now = DateTime.now();
    int presentCount = 0;
    int lateCount = 0;
    int leaveCount = 0;

    for (var record in history) {
      if (record.date.year == now.year && record.date.month == now.month) {
        if (record.status == 'On Time') {
          presentCount++;
        } else if (record.status == 'Late') {
          lateCount++;
        } else if (record.status == 'Leave') {
          leaveCount++;
        }
      }
    }

    final Map<int, String> publicHolidays = {17: "Company Anniversary"};

    int workingDaysSoFar = 0;
    for (int i = 1; i <= now.day; i++) {
      final d = DateTime(now.year, now.month, i);
      if (d.weekday != DateTime.sunday &&
          d.weekday != DateTime.saturday &&
          !publicHolidays.containsKey(i)) {
        workingDaysSoFar++;
      }
    }

    int absentCount =
        workingDaysSoFar - (presentCount + lateCount + leaveCount);
    if (absentCount < 0) absentCount = 0;

    int totalValid = presentCount + lateCount + leaveCount + absentCount;
    int attendancePercentage = totalValid == 0
        ? 0
        : ((presentCount + lateCount) / totalValid * 100).round();

    final values = [
      presentCount.toDouble(),
      lateCount.toDouble(),
      leaveCount.toDouble(),
      absentCount.toDouble(),
    ];

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(_kRadius),
        border: Border.all(color: kCardBorder.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'My Attendance Overview',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: kTextPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _kPrimary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Current Month',
                  style: TextStyle(
                    color: _kPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Column(
            children: [
              Center(
                child: SizedBox(
                  width: 140,
                  height: 140,
                  child: CustomPaint(
                    painter: _PremiumDonutPainter(
                      colors: const [_kSuccess, _kWarning, _kLeave, _kDanger],
                      values: values,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$attendancePercentage%',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 28,
                              color: kTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Attendance',
                            style: TextStyle(
                              fontSize: 12,
                              color: kTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 24),

              Wrap(
                alignment: WrapAlignment.center,
                spacing: 24,
                runSpacing: 12,
                children: [
                  _legendRow(
                    _kSuccess,
                    '$presentCount',
                    'Present',
                    kTextPrimary,
                    kTextSecondary,
                  ),
                  _legendRow(
                    _kWarning,
                    '$lateCount',
                    'Late',
                    kTextPrimary,
                    kTextSecondary,
                  ),
                  _legendRow(
                    _kLeave,
                    '$leaveCount',
                    'Leave',
                    kTextPrimary,
                    kTextSecondary,
                  ),
                  _legendRow(
                    _kDanger,
                    '$absentCount',
                    'Absent',
                    kTextPrimary,
                    kTextSecondary,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendRow(
    Color color,
    String value,
    String label,
    Color textPrimary,
    Color textSecondary,
  ) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: textPrimary,
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 12, color: textSecondary)),
      ],
    );
  }
}

class _PremiumDonutPainter extends CustomPainter {
  final List<Color> colors;
  final List<double> values;

  _PremiumDonutPainter({required this.colors, required this.values});

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.reduce((a, b) => a + b);
    var startAngle = -pi / 2;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;

    final center = Offset(size.width / 2, size.height / 2);
    final radius =
        min(size.width / 2, size.height / 2) - (paint.strokeWidth / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Track
    paint.color = const Color(0xFF94A3B8).withValues(alpha: 0.1);
    canvas.drawCircle(center, radius, paint);

    if (total <= 0) return;

    for (int i = 0; i < values.length; i++) {
      if (values[i] == 0) continue;
      final sweepAngle = (values[i] / total) * 2 * pi;
      paint.color = colors[i];
      canvas.drawArc(rect, startAngle, sweepAngle - 0.12, false, paint);
      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
