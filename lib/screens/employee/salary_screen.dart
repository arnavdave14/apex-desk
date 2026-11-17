import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/monthly_sheet_model.dart';
import '../../services/attendance_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/glass_styles.dart';
import '../../animations/fade_slide_transition.dart';
import '../../animations/animated_progress_ring.dart';
import '../../widgets/premium/toast_service.dart';

final employeeSalarySummaryProvider =
    FutureProvider.autoDispose<EmployeeSalarySummaryResponse?>((ref) {
  return AttendanceService().getEmployeeSalarySummary(months: 6);
});

class SalaryScreen extends ConsumerWidget {
  const SalaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final salaryAsync = ref.watch(employeeSalarySummaryProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: salaryAsync.when(
        loading: () => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(strokeWidth: 2.5),
              const SizedBox(height: 16),
              Text(
                'Calculating salary breakdown...',
                style: TextStyle(
                  fontSize: 14,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () => ref.invalidate(employeeSalarySummaryProvider),
                icon: const Icon(LucideIcons.refreshCw, size: 14),
                label: const Text('Refresh / Retry'),
              ),
            ],
          ),
        ),
        error: (err, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.alertCircle, color: AppColors.error, size: 36),
              const SizedBox(height: 12),
              Text('Unable to load salary summary: $err'),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => ref.invalidate(employeeSalarySummaryProvider),
                icon: const Icon(LucideIcons.refreshCw, size: 14),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: (summary) {
          if (summary == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.wallet, size: 40, color: AppColors.primary),
                  const SizedBox(height: 12),
                  const Text('No salary record available yet.'),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => ref.invalidate(employeeSalarySummaryProvider),
                    icon: const Icon(LucideIcons.refreshCw, size: 14),
                    label: const Text('Refresh'),
                  ),
                ],
              ),
            );
          }

          final cur = summary.currentMonth;
          final pct = (cur.monthlySalary > 0)
              ? (cur.calculatedSalary / cur.monthlySalary).clamp(0.0, 1.0)
              : 0.0;
          final dojFormatted = _formatDoj(summary.joiningDate);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    FadeSlideTransition(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Salary & Payslips",
                            style: Theme.of(context)
                                .textTheme
                                .headlineMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white
                                      : AppColors.textPrimaryLight,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Working-day prorated calculation (DOJ: $dojFormatted)',
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.textSecondaryLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          ref.invalidate(employeeSalarySummaryProvider),
                      icon: const Icon(LucideIcons.refreshCw, size: 14),
                      label: const Text('Refresh'),
                    ),
                  ],
                ),
                const SizedBox(height: 28),

                LayoutBuilder(
                  builder: (context, constraints) {
                    final isNarrow = constraints.maxWidth < 900;
                    final breakdownCard = FadeSlideTransition(
                      delay: const Duration(milliseconds: 100),
                      child: Container(
                        padding: const EdgeInsets.all(28),
                        decoration: GlassStyles.containerDecoration(context),
                        child: Column(
                          children: [
                            Text(
                              "${cur.label} Payable",
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white
                                        : AppColors.textPrimaryLight,
                                  ),
                            ),
                            const SizedBox(height: 20),
                            AnimatedProgressRing(
                              percentage: pct,
                              size: 140,
                              strokeWidth: 14,
                              progressGradient: AppColors.primaryGradient,
                            ),
                            const SizedBox(height: 20),
                            Text(
                              "₹${_fmt(cur.calculatedSalary.round())}",
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white
                                        : AppColors.textPrimaryLight,
                                  ),
                            ),
                            Text(
                              "of ₹${_fmt(cur.monthlySalary.round())} monthly salary",
                              style: TextStyle(
                                color: isDark
                                    ? AppColors.textSecondaryDark
                                    : AppColors.textSecondaryLight,
                              ),
                            ),
                            const SizedBox(height: 20),
                            const Divider(),
                            const SizedBox(height: 12),
                            _salaryRow(
                              'Date of Joining (DOJ)',
                              dojFormatted,
                              const Color(0xFF6366F1),
                              isDark,
                            ),
                            _salaryRow(
                              'Month Working Days',
                              '${cur.monthWorkingDays} days',
                              AppColors.primary,
                              isDark,
                            ),
                            _salaryRow(
                              'Daily Working Rate',
                              '₹${_fmt(cur.dailyRate.round())}/day',
                              const Color(0xFF0D9488),
                              isDark,
                            ),
                            const Divider(),
                            _salaryRow(
                              'Worked / Present Days',
                              '${_fmtDays(cur.presentDays)} days',
                              AppColors.success,
                              isDark,
                            ),
                            _salaryRow(
                              'Paid Leaves',
                              '${cur.paidLeaveDays} days',
                              const Color(0xFF3B82F6),
                              isDark,
                            ),
                            _salaryRow(
                              'Payable Working Days',
                              '${_fmtDays(cur.payableDays)} / ${cur.monthWorkingDays} days',
                              AppColors.primary,
                              isDark,
                            ),
                            if (cur.absentDays > 0 || cur.unpaidLeaveDays > 0)
                              _salaryRow(
                                'Unpaid / Absent',
                                '${cur.absentDays + cur.unpaidLeaveDays} days',
                                AppColors.error,
                                isDark,
                              ),
                          ],
                        ),
                      ),
                    );

                    final historyCard = FadeSlideTransition(
                      delay: const Duration(milliseconds: 200),
                      child: Container(
                        padding: const EdgeInsets.all(28),
                        decoration: GlassStyles.containerDecoration(context),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  "Monthly Salary History",
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: isDark
                                            ? Colors.white
                                            : AppColors.textPrimaryLight,
                                      ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF6366F1)
                                        .withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Text(
                                    "Working-Day Prorated",
                                    style: TextStyle(
                                      color: Color(0xFF6366F1),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),
                            if (summary.history.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 24),
                                child: Text('No monthly salary records yet.'),
                              )
                            else
                              ...summary.history.map(
                                (item) => _payslipRow(context, item, isDark),
                              ),
                          ],
                        ),
                      ),
                    );

                    if (isNarrow) {
                      return Column(
                        children: [
                          breakdownCard,
                          const SizedBox(height: 24),
                          historyCard,
                        ],
                      );
                    }

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 1, child: breakdownCard),
                        const SizedBox(width: 24),
                        Expanded(flex: 2, child: historyCard),
                      ],
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _salaryRow(String label, String value, Color color, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 10),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ],
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: isDark ? Colors.white : AppColors.textPrimaryLight,
            ),
          ),
        ],
      ),
    );
  }

  Widget _payslipRow(
    BuildContext context,
    EmployeeSalaryMonthItem item,
    bool isDark,
  ) {
    final isCurrent = item.status == 'In Progress';
    final badgeColor = isCurrent ? const Color(0xFF3B82F6) : AppColors.success;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : Colors.black.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              LucideIcons.fileText,
              color: AppColors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.label,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : AppColors.textPrimaryLight,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  "Payable: ${_fmtDays(item.payableDays)} / ${item.monthWorkingDays} working days  |  Gross: ₹${_fmt(item.monthlySalary.round())}  |  Net: ₹${_fmt(item.calculatedSalary.round())}",
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              item.status,
              style: TextStyle(
                color: badgeColor,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 12),
          IconButton(
            icon: const Icon(
              LucideIcons.info,
              size: 18,
              color: AppColors.primary,
            ),
            onPressed: () {
              ToastService.info(
                context,
                "${item.label}: ${_fmtDays(item.payableDays)} payable days × ₹${_fmt(item.dailyRate.round())}/day = ₹${_fmt(item.calculatedSalary.round())}",
                title: 'Salary Formula (Method A)',
                source: 'Salary',
              );
            },
            tooltip: 'Breakdown',
          ),
        ],
      ),
    );
  }

  String _formatDoj(String? iso) {
    if (iso == null || iso.trim().isEmpty) return '--';
    final parsed = DateTime.tryParse(iso.split('T').first);
    if (parsed == null) return iso;
    return DateFormat('dd MMM yyyy').format(parsed);
  }

  String _fmtDays(double val) =>
      val % 1 == 0 ? val.toInt().toString() : val.toStringAsFixed(1);

  String _fmt(int amount) {
    return amount.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (m) => '${m[1]},',
    );
  }
}
