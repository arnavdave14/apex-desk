import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../theme/app_colors.dart';
import '../../theme/glass_styles.dart';
import '../../animations/fade_slide_transition.dart';
import '../../animations/animated_progress_ring.dart';

class SalaryScreen extends ConsumerWidget {
  const SalaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final payslips = [
      _Payslip(
        month: 'June 2026',
        gross: 75000,
        net: 62400,
        status: 'Credited',
      ),
      _Payslip(month: 'May 2026', gross: 75000, net: 62400, status: 'Credited'),
      _Payslip(
        month: 'April 2026',
        gross: 70000,
        net: 58100,
        status: 'Credited',
      ),
      _Payslip(
        month: 'March 2026',
        gross: 70000,
        net: 58100,
        status: 'Credited',
      ),
      _Payslip(
        month: 'February 2026',
        gross: 70000,
        net: 57600,
        status: 'Credited',
      ),
    ];

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FadeSlideTransition(
              child: Text(
                "Salary & Payslips",
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                ),
              ),
            ),
            const SizedBox(height: 32),

            // Top row
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // CTC Breakdown
                Expanded(
                  flex: 1,
                  child: FadeSlideTransition(
                    delay: const Duration(milliseconds: 100),
                    child: Container(
                      padding: const EdgeInsets.all(28),
                      decoration: GlassStyles.containerDecoration(context),
                      child: Column(
                        children: [
                          Text(
                            "Net Salary",
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white
                                      : AppColors.textPrimaryLight,
                                ),
                          ),
                          const SizedBox(height: 20),
                          const AnimatedProgressRing(
                            percentage: 0.832,
                            size: 140,
                            strokeWidth: 14,
                            progressGradient: AppColors.primaryGradient,
                          ),
                          const SizedBox(height: 20),
                          Text(
                            "₹62,400",
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white
                                      : AppColors.textPrimaryLight,
                                ),
                          ),
                          Text(
                            "of ₹75,000 gross",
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
                            'Basic Salary',
                            '₹45,000',
                            AppColors.primary,
                            isDark,
                          ),
                          _salaryRow(
                            'HRA',
                            '₹15,000',
                            AppColors.success,
                            isDark,
                          ),
                          _salaryRow(
                            'Special Allowance',
                            '₹15,000',
                            Colors.indigo,
                            isDark,
                          ),
                          const Divider(),
                          _salaryRow(
                            'PF Deduction',
                            '-₹5,400',
                            AppColors.error,
                            isDark,
                          ),
                          _salaryRow(
                            'TDS',
                            '-₹7,200',
                            AppColors.warning,
                            isDark,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                // Payslip List
                Expanded(
                  flex: 2,
                  child: FadeSlideTransition(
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
                                "Payslip History",
                                style: Theme.of(context).textTheme.titleLarge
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
                                  color: AppColors.success.withValues(
                                    alpha: 0.1,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Text(
                                  "All Credited",
                                  style: TextStyle(
                                    color: AppColors.success,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          ...payslips.map(
                            (p) => _payslipRow(context, p, isDark),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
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

  Widget _payslipRow(BuildContext context, _Payslip p, bool isDark) {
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
                  p.month,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : AppColors.textPrimaryLight,
                  ),
                ),
                Text(
                  "Gross: ₹${_fmt(p.gross)}  |  Net: ₹${_fmt(p.net)}",
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              "Credited",
              style: TextStyle(
                color: AppColors.success,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 12),
          IconButton(
            icon: const Icon(
              LucideIcons.download,
              size: 18,
              color: AppColors.primary,
            ),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text("Downloading ${p.month} payslip..."),
                  backgroundColor: AppColors.primary,
                ),
              );
            },
            tooltip: 'Download',
          ),
        ],
      ),
    );
  }

  String _fmt(int amount) {
    return amount.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (m) => '${m[1]},',
    );
  }
}

class _Payslip {
  final String month, status;
  final int gross, net;
  _Payslip({
    required this.month,
    required this.gross,
    required this.net,
    required this.status,
  });
}
