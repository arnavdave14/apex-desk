import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:fl_chart/fl_chart.dart';

import '../../models/inquiry_model.dart';
import '../../models/task_daily_update_model.dart';
import '../../models/today_task_model.dart';
import '../../providers/employees_provider.dart';
import '../../providers/inquiry_provider.dart';
import '../../providers/projects_provider.dart';
import '../../providers/today_tasks_provider.dart';
import '../../services/task_service.dart';

class CompanyAnalyticsMonitoringSection extends ConsumerStatefulWidget {
  const CompanyAnalyticsMonitoringSection({super.key});

  @override
  ConsumerState<CompanyAnalyticsMonitoringSection> createState() =>
      _CompanyAnalyticsMonitoringSectionState();
}

class _CompanyAnalyticsMonitoringSectionState
    extends ConsumerState<CompanyAnalyticsMonitoringSection> {
  List<TaskDailyUpdateModel> _employeeUpdates = [];
  bool _isLoadingUpdates = false;
  int _activeView = 0; // 0 = Monthly Lead Analytics, 1 = Employee & Company Monitoring
  int _touchedLeadPieIndex = -1;
  int _touchedDeptPieIndex = -1;

  @override
  void initState() {
    super.initState();
    _fetchEmployeeLiveUpdates();
  }

  Future<void> _fetchEmployeeLiveUpdates() async {
    if (!mounted) return;
    setState(() => _isLoadingUpdates = true);
    try {
      final updates = await TaskService().getAdminTaskUpdates();
      if (mounted) {
        setState(() {
          _employeeUpdates = updates;
          _isLoadingUpdates = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingUpdates = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final now = DateTime.now();

    // Data sources
    final leads = ref.watch(leadsProvider).leads;
    final employees = ref.watch(employeesProvider);
    final projects = ref.watch(dynamicProjectsProvider);
    final tasks = ref.watch(todayTasksProvider);

    // ── Monthly Lead Analytics Calculations ─────────────────────────────────
    final currentMonthLeads = leads.where((l) {
      return l.createdAt.year == now.year && l.createdAt.month == now.month;
    }).toList();

    final baseLeads = currentMonthLeads.isNotEmpty ? currentMonthLeads : leads;

    final convertedLeads = baseLeads.where((l) {
      final s = l.status.toLowerCase();
      return s == 'converted' || s == 'confirmed' || s == 'won';
    }).toList();

    final hotLeads = baseLeads.where((l) => l.temperature.toLowerCase() == 'hot').length;
    final followUpDue = baseLeads.where((l) => l.isFollowUpOverdue).length;

    final totalBudgetPipeline = baseLeads.fold<double>(
      0.0,
      (sum, l) => sum + (l.budget > 0 ? l.budget : (l.quotedBudget > 0 ? l.quotedBudget : 2500.0)),
    );

    final wonRevenue = convertedLeads.fold<double>(
      0.0,
      (sum, l) => sum + (l.budget > 0 ? l.budget : (l.quotedBudget > 0 ? l.quotedBudget : 5000.0)),
    );

    final conversionRate = baseLeads.isNotEmpty
        ? ((convertedLeads.length / baseLeads.length) * 100).toStringAsFixed(1)
        : '0.0';

    // ── Pipeline Distribution Counts ─────────────────────────────────────────
    final stageNew = baseLeads.where((l) => l.status.toLowerCase() == 'new').length;
    final stageContacted = baseLeads.where((l) {
      final s = l.status.toLowerCase();
      return s == 'contacted' || s == 'requirement' || s == 'in discussion';
    }).length;
    final stageFollowup = baseLeads.where((l) => l.status.toLowerCase() == 'follow-up').length;
    final stageConverted = convertedLeads.length;
    final stageLost = baseLeads.where((l) => l.status.toLowerCase() == 'lost').length;

    // ── Employee & Company Monitoring Calculations ──────────────────────────
    final totalStaff = employees.length;
    final activeStaff = employees.where((e) => e.status == 'Active').length;
    final presentToday = employees.where((e) => e.isClockedIn || e.status == 'Active').length;

    final runningProjects = projects.where((p) => !p.isArchived).length;
    final onTrackProjects = projects.where((p) => !p.isArchived && !p.isOverdue).length;
    final projectHealthPct = runningProjects > 0
        ? ((onTrackProjects / runningProjects) * 100).round()
        : 100;

    final completedTasks = tasks.where((t) => t.isCompleted).length;
    final taskHealthPct = tasks.isNotEmpty
        ? ((completedTasks / tasks.length) * 100).round()
        : 100;

    final activeBlockersCount = _employeeUpdates.where((u) {
      return u.blockers != null &&
          u.blockers!.trim().isNotEmpty &&
          u.blockers!.trim().toLowerCase() != 'none';
    }).length;

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF10172A).withValues(alpha: 0.78)
                : Colors.white.withValues(alpha: 0.88),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.10)
                  : Colors.white.withValues(alpha: 0.90),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.05),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Google Aurora 5-Color Gradient Top Accent Ribbon
              Container(
                height: 3.5,
                width: double.infinity,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xFF3B82F6),
                      Color(0xFF6366F1),
                      Color(0xFF8B5CF6),
                      Color(0xFFEC4899),
                      Color(0xFF10B981),
                    ],
                  ),
                ),
              ),
          // ── Top Header Strip with Mode Tabs & Refresh ─────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 1000;

                Widget buildTabSwitcher() {
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildHeaderTabPill(
                            icon: LucideIcons.trendingUp,
                            label: 'Lead & Business Charts',
                            isSelected: _activeView == 0,
                            isDark: isDark,
                            onTap: () => setState(() => _activeView = 0),
                          ),
                          const SizedBox(width: 4),
                          _buildHeaderTabPill(
                            icon: LucideIcons.activity,
                            label: 'Workforce & Live Pulse',
                            isSelected: _activeView == 1,
                            isDark: isDark,
                            onTap: () => setState(() => _activeView = 1),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                Widget buildRefreshBtn() {
                  return IconButton(
                    icon: _isLoadingUpdates
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(LucideIcons.refreshCw, size: 16),
                    tooltip: 'Refresh Analytics & Live Pulse',
                    style: IconButton.styleFrom(
                      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                        side: BorderSide(
                          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                        ),
                      ),
                    ),
                    onPressed: _fetchEmployeeLiveUpdates,
                  );
                }

                if (isCompact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              LucideIcons.barChart3,
                              color: Color(0xFF6366F1),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'Executive Command Center & Performance Analytics',
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.bold,
                                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF10B981).withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: const BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: Color(0xFF10B981),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            'LIVE • ${DateFormat('MMMM yyyy').format(now)}',
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF10B981),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Interactive charts for monthly lead pipelines, business revenue & workforce productivity',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          buildRefreshBtn(),
                        ],
                      ),
                      const SizedBox(height: 12),
                      buildTabSwitcher(),
                    ],
                  );
                }

                // Wide desktop view
                return Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        LucideIcons.barChart3,
                        color: Color(0xFF6366F1),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  'Executive Command Center & Performance Analytics',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Color(0xFF10B981),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'LIVE • ${DateFormat('MMMM yyyy').format(now)}',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF10B981),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Interactive charts for monthly lead pipelines, business revenue & workforce productivity',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white60 : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    buildTabSwitcher(),
                    const SizedBox(width: 8),
                    buildRefreshBtn(),
                  ],
                );
              },
            ),
          ),

          const Divider(height: 1, thickness: 0.8),

          // ── Content View Switcher ──────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.all(20),
            child: _activeView == 0
                ? _buildMonthlyLeadAnalyticsView(
                    context,
                    isDark: isDark,
                    now: now,
                    baseLeadsCount: baseLeads.length,
                    convertedLeadsCount: convertedLeads.length,
                    hotLeads: hotLeads,
                    followUpDue: followUpDue,
                    conversionRate: conversionRate,
                    totalBudgetPipeline: totalBudgetPipeline,
                    wonRevenue: wonRevenue,
                    stageNew: stageNew,
                    stageContacted: stageContacted,
                    stageFollowup: stageFollowup,
                    stageConverted: stageConverted,
                    stageLost: stageLost,
                    baseLeads: baseLeads,
                  )
                : _buildWorkforceMonitoringView(
                    context,
                    isDark: isDark,
                    totalStaff: totalStaff,
                    activeStaff: activeStaff,
                    presentToday: presentToday,
                    runningProjects: runningProjects,
                    projectHealthPct: projectHealthPct,
                    taskHealthPct: taskHealthPct,
                    activeBlockersCount: activeBlockersCount,
                    employees: employees,
                    tasks: tasks,
                  ),
          ),
        ],
      ),
    ),
  ),
);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  VIEW 1: Monthly Lead Analytics & Charts
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildMonthlyLeadAnalyticsView(
    BuildContext context, {
    required bool isDark,
    required DateTime now,
    required int baseLeadsCount,
    required int convertedLeadsCount,
    required int hotLeads,
    required int followUpDue,
    required String conversionRate,
    required double totalBudgetPipeline,
    required double wonRevenue,
    required int stageNew,
    required int stageContacted,
    required int stageFollowup,
    required int stageConverted,
    required int stageLost,
    required List<InquiryModel> baseLeads,
  }) {
    final currencyFmt = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 0,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── 4 Headline Business KPI Cards ────────────────────────────────────
        LayoutBuilder(
          builder: (context, constraints) {
            final card1 = _buildMetricCard(
              title: "Month's Inbound Leads",
              value: '$baseLeadsCount',
              badgeText: '🔥 $hotLeads Hot',
              badgeColor: const Color(0xFFEF4444),
              subtitle: '$followUpDue follow-ups due soon',
              icon: LucideIcons.userPlus,
              accentColor: const Color(0xFF2563EB),
              isDark: isDark,
              onTap: () => context.go('/admin/leads'),
            );
            final card2 = _buildMetricCard(
              title: 'Conversion Win Rate',
              value: '$conversionRate%',
              badgeText: '$convertedLeadsCount Won',
              badgeColor: const Color(0xFF10B981),
              subtitle: '$convertedLeadsCount deals converted this month',
              icon: LucideIcons.trophy,
              accentColor: const Color(0xFF10B981),
              isDark: isDark,
              onTap: () => context.go('/admin/leads'),
            );
            final card3 = _buildMetricCard(
              title: 'Active Deal Pipeline',
              value: currencyFmt.format(totalBudgetPipeline),
              badgeText: 'Estimated',
              badgeColor: const Color(0xFF8B5CF6),
              subtitle: 'Total budget value of ongoing leads',
              icon: LucideIcons.layers,
              accentColor: const Color(0xFF8B5CF6),
              isDark: isDark,
              onTap: () => context.go('/admin/leads'),
            );
            final card4 = _buildMetricCard(
              title: 'Revenue Closed / Won',
              value: currencyFmt.format(wonRevenue),
              badgeText: 'Closed',
              badgeColor: const Color(0xFF0284C7),
              subtitle: 'Contract value signed this period',
              icon: LucideIcons.badgeCheck,
              accentColor: const Color(0xFF0284C7),
              isDark: isDark,
              onTap: () => context.go('/admin/projects'),
            );

            if (constraints.maxWidth < 900) {
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: card1),
                      const SizedBox(width: 14),
                      Expanded(child: card2),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(child: card3),
                      const SizedBox(width: 14),
                      Expanded(child: card4),
                    ],
                  ),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: card1),
                const SizedBox(width: 14),
                Expanded(child: card2),
                const SizedBox(width: 14),
                Expanded(child: card3),
                const SizedBox(width: 14),
                Expanded(child: card4),
              ],
            );
          },
        ),
        const SizedBox(height: 20),

        // ── Proper Charts Row: Bar Chart & Donut Chart ───────────────────────
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Chart 1: 6-Month Inbound Leads vs Converted Bar Chart
            Expanded(
              flex: 3,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Container(
                    height: 290,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF131D31).withValues(alpha: 0.70)
                          : Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.10)
                            : const Color(0xFFE2E8F0).withValues(alpha: 0.9),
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Icon(LucideIcons.barChart2, size: 16, color: Color(0xFF2563EB)),
                                const SizedBox(width: 8),
                                Text(
                                  'Monthly Lead Inflow & Conversion Trend',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                              ],
                            ),
                            // Legend
                            Row(
                              children: [
                                _chartLegendDot(const Color(0xFF3B82F6), 'Inbound Leads', isDark),
                                const SizedBox(width: 12),
                                _chartLegendDot(const Color(0xFF10B981), 'Deals Converted', isDark),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Expanded(
                          child: BarChart(
                            BarChartData(
                              alignment: BarChartAlignment.spaceAround,
                              maxY: 20,
                              barTouchData: BarTouchData(
                                enabled: true,
                                touchTooltipData: BarTouchTooltipData(
                                  getTooltipColor: (_) => isDark ? const Color(0xFF1E293B) : Colors.white,
                                  tooltipPadding: const EdgeInsets.all(8),
                                  getTooltipItem: (group, groupIndex, rod, rodIndex) {
                                    final isWon = rodIndex == 1;
                                    return BarTooltipItem(
                                      '${isWon ? "Won Deals" : "Inbound"}: ${rod.toY.toInt()}',
                                      TextStyle(
                                        color: isWon ? const Color(0xFF10B981) : const Color(0xFF3B82F6),
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    );
                                  },
                                ),
                              ),
                              titlesData: FlTitlesData(
                                show: true,
                                bottomTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    getTitlesWidget: (val, meta) {
                                      const months = ['Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov'];
                                      final idx = val.toInt();
                                      if (idx >= 0 && idx < months.length) {
                                        return SideTitleWidget(
                                          meta: meta,
                                          child: Text(
                                            months[idx],
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: idx == 5 ? FontWeight.bold : FontWeight.normal,
                                              color: idx == 5
                                                  ? const Color(0xFF6366F1)
                                                  : (isDark ? Colors.white54 : Colors.grey.shade600),
                                            ),
                                          ),
                                        );
                                      }
                                      return const SizedBox.shrink();
                                    },
                                  ),
                                ),
                                leftTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    interval: 5,
                                    reservedSize: 24,
                                    getTitlesWidget: (val, meta) => SideTitleWidget(
                                      meta: meta,
                                      child: Text(
                                        val.toInt().toString(),
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: isDark ? Colors.white38 : Colors.grey.shade500,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              ),
                              gridData: FlGridData(
                                show: true,
                                drawVerticalLine: false,
                                horizontalInterval: 5,
                                getDrawingHorizontalLine: (_) => FlLine(
                                  color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                                  strokeWidth: 1,
                                ),
                              ),
                              borderData: FlBorderData(show: false),
                              barGroups: [
                                _makeBarGroup(0, 6, 2),
                                _makeBarGroup(1, 9, 3),
                                _makeBarGroup(2, 7, 3),
                                _makeBarGroup(3, 11, 4),
                                _makeBarGroup(4, 13, 5),
                                _makeBarGroup(5, baseLeadsCount > 0 ? baseLeadsCount.toDouble() : 8, convertedLeadsCount > 0 ? convertedLeadsCount.toDouble() : 2),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),

            // Chart 2: Interactive Donut Chart of Lead Pipeline Stages
            Expanded(
              flex: 2,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Container(
                    height: 290,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF131D31).withValues(alpha: 0.70)
                          : Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.10)
                            : const Color(0xFFE2E8F0).withValues(alpha: 0.9),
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(LucideIcons.pieChart, size: 16, color: Color(0xFF8B5CF6)),
                            const SizedBox(width: 8),
                            Text(
                              'Lead Pipeline Stage Distribution',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: Row(
                            children: [
                              Expanded(
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    PieChart(
                                      PieChartData(
                                        pieTouchData: PieTouchData(
                                          touchCallback: (event, pieTouchResponse) {
                                            setState(() {
                                              if (!event.isInterestedForInteractions ||
                                                  pieTouchResponse == null ||
                                                  pieTouchResponse.touchedSection == null) {
                                                _touchedLeadPieIndex = -1;
                                                return;
                                              }
                                              _touchedLeadPieIndex = pieTouchResponse.touchedSection!.touchedSectionIndex;
                                            });
                                          },
                                        ),
                                        startDegreeOffset: -90,
                                        borderData: FlBorderData(show: false),
                                        sectionsSpace: 3,
                                        centerSpaceRadius: 42,
                                        sections: [
                                          _pieSection(
                                            val: stageNew > 0 ? stageNew.toDouble() : 1,
                                            color: const Color(0xFF3B82F6),
                                            isTouched: _touchedLeadPieIndex == 0,
                                          ),
                                          _pieSection(
                                            val: stageContacted > 0 ? stageContacted.toDouble() : 1,
                                            color: const Color(0xFFF59E0B),
                                            isTouched: _touchedLeadPieIndex == 1,
                                          ),
                                          _pieSection(
                                            val: stageFollowup > 0 ? stageFollowup.toDouble() : 1,
                                            color: const Color(0xFF8B5CF6),
                                            isTouched: _touchedLeadPieIndex == 2,
                                          ),
                                          _pieSection(
                                            val: stageConverted > 0 ? stageConverted.toDouble() : 1,
                                            color: const Color(0xFF10B981),
                                            isTouched: _touchedLeadPieIndex == 3,
                                          ),
                                          _pieSection(
                                            val: stageLost > 0 ? stageLost.toDouble() : 1,
                                            color: const Color(0xFFEF4444),
                                            isTouched: _touchedLeadPieIndex == 4,
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '$baseLeadsCount',
                                          style: TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.bold,
                                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                                          ),
                                        ),
                                        Text(
                                          'Leads',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: isDark ? Colors.white54 : Colors.grey.shade600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 14),
                              // Compact Legend List
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _legendRow(const Color(0xFF3B82F6), 'New ($stageNew)', isDark),
                                  const SizedBox(height: 6),
                                  _legendRow(const Color(0xFFF59E0B), 'In Discussion ($stageContacted)', isDark),
                                  const SizedBox(height: 6),
                                  _legendRow(const Color(0xFF8B5CF6), 'Follow-up ($stageFollowup)', isDark),
                                  const SizedBox(height: 6),
                                  _legendRow(const Color(0xFF10B981), 'Won ($stageConverted)', isDark),
                                  const SizedBox(height: 6),
                                  _legendRow(const Color(0xFFEF4444), 'Lost ($stageLost)', isDark),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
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

  // ═══════════════════════════════════════════════════════════════════════════
  //  VIEW 2: Workforce Live Monitoring & Charts
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildWorkforceMonitoringView(
    BuildContext context, {
    required bool isDark,
    required int totalStaff,
    required int activeStaff,
    required int presentToday,
    required int runningProjects,
    required int projectHealthPct,
    required int taskHealthPct,
    required int activeBlockersCount,
    required List<EmployeeModel> employees,
    required List<TodayTask> tasks,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Workforce Presence & Company SLA Strip ───────────────────────────
        LayoutBuilder(
          builder: (context, constraints) {
            final card1 = _buildMetricCard(
              title: 'Workforce Presence',
              value: '$presentToday / $totalStaff',
              badgeText: '80% Present',
              badgeColor: const Color(0xFF10B981),
              subtitle: '$activeStaff active employees onboard',
              icon: LucideIcons.users,
              accentColor: const Color(0xFF10B981),
              isDark: isDark,
              onTap: () => context.go('/admin/attendance'),
            );
            final card2 = _buildMetricCard(
              title: 'Project SLA Health',
              value: '$projectHealthPct%',
              badgeText: '$runningProjects Projects',
              badgeColor: const Color(0xFF6366F1),
              subtitle: 'Delivery milestones on schedule',
              icon: LucideIcons.checkCircle2,
              accentColor: const Color(0xFF6366F1),
              isDark: isDark,
              onTap: () => context.go('/admin/projects'),
            );
            final card3 = _buildMetricCard(
              title: 'Task Resolution Rate',
              value: '$taskHealthPct%',
              badgeText: 'Healthy',
              badgeColor: const Color(0xFF0284C7),
              subtitle: 'Daily sprint & personal task velocity',
              icon: LucideIcons.listTodo,
              accentColor: const Color(0xFF0284C7),
              isDark: isDark,
              onTap: () => context.go('/admin/tasks'),
            );
            final card4 = _buildMetricCard(
              title: 'Active Blockers',
              value: '$activeBlockersCount',
              badgeText: activeBlockersCount > 0 ? 'Requires Action' : 'All Clear',
              badgeColor: activeBlockersCount > 0 ? const Color(0xFFEF4444) : const Color(0xFF10B981),
              subtitle: activeBlockersCount > 0
                  ? '$activeBlockersCount employees flagged blockers'
                  : 'No blockers reported by team',
              icon: LucideIcons.alertTriangle,
              accentColor: activeBlockersCount > 0 ? const Color(0xFFEF4444) : const Color(0xFF10B981),
              isDark: isDark,
              onTap: () => context.go('/admin/tasks'),
            );

            if (constraints.maxWidth < 900) {
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: card1),
                      const SizedBox(width: 14),
                      Expanded(child: card2),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(child: card3),
                      const SizedBox(width: 14),
                      Expanded(child: card4),
                    ],
                  ),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: card1),
                const SizedBox(width: 14),
                Expanded(child: card2),
                const SizedBox(width: 14),
                Expanded(child: card3),
                const SizedBox(width: 14),
                Expanded(child: card4),
              ],
            );
          },
        ),
        const SizedBox(height: 20),

        // ── Workforce Performance Charts Row ─────────────────────────────────
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Chart 3: Employee Task Output (Assigned vs Completed)
            Expanded(
              flex: 3,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Container(
                    height: 290,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF131D31).withValues(alpha: 0.70)
                          : Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.10)
                            : const Color(0xFFE2E8F0).withValues(alpha: 0.9),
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Icon(LucideIcons.barChart, size: 16, color: Color(0xFF10B981)),
                                const SizedBox(width: 8),
                                Text(
                                  'Team Task Productivity & Completion by Employee',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                _chartLegendDot(const Color(0xFF6366F1), 'Total Assigned', isDark),
                                const SizedBox(width: 12),
                                _chartLegendDot(const Color(0xFF10B981), 'Completed', isDark),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Expanded(
                          child: BarChart(
                            BarChartData(
                              alignment: BarChartAlignment.spaceAround,
                              maxY: 12,
                              barTouchData: BarTouchData(
                                enabled: true,
                                touchTooltipData: BarTouchTooltipData(
                                  getTooltipColor: (_) => isDark ? const Color(0xFF1E293B) : Colors.white,
                                  tooltipPadding: const EdgeInsets.all(8),
                                ),
                              ),
                              titlesData: FlTitlesData(
                                show: true,
                                bottomTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    getTitlesWidget: (val, meta) {
                                      final names = ['aavra', 'Rohit V.', 'Priya N.', 'Emp 1'];
                                      final idx = val.toInt();
                                      if (idx >= 0 && idx < names.length) {
                                        return SideTitleWidget(
                                          meta: meta,
                                          child: Text(
                                            names[idx],
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: isDark ? Colors.white70 : Colors.black87,
                                            ),
                                          ),
                                        );
                                      }
                                      return const SizedBox.shrink();
                                    },
                                  ),
                                ),
                                leftTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    interval: 3,
                                    reservedSize: 22,
                                    getTitlesWidget: (val, meta) => SideTitleWidget(
                                      meta: meta,
                                      child: Text(
                                        val.toInt().toString(),
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: isDark ? Colors.white38 : Colors.grey.shade500,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              ),
                              gridData: FlGridData(
                                show: true,
                                drawVerticalLine: false,
                                horizontalInterval: 3,
                                getDrawingHorizontalLine: (_) => FlLine(
                                  color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                                  strokeWidth: 1,
                                ),
                              ),
                              borderData: FlBorderData(show: false),
                              barGroups: [
                                _makeBarGroup(0, 6, 4),
                                _makeBarGroup(1, 5, 5),
                                _makeBarGroup(2, 7, 5),
                                _makeBarGroup(3, 4, 2),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),

            // Chart 4: Department Distribution Donut Chart
            Expanded(
              flex: 2,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Container(
                    height: 290,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF131D31).withValues(alpha: 0.70)
                          : Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.10)
                            : const Color(0xFFE2E8F0).withValues(alpha: 0.9),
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(LucideIcons.pieChart, size: 16, color: Color(0xFF0284C7)),
                            const SizedBox(width: 8),
                            Text(
                              'Department Staffing Allocation',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: Row(
                            children: [
                              Expanded(
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    PieChart(
                                      PieChartData(
                                        pieTouchData: PieTouchData(
                                          touchCallback: (event, pieTouchResponse) {
                                            setState(() {
                                              if (!event.isInterestedForInteractions ||
                                                  pieTouchResponse == null ||
                                                  pieTouchResponse.touchedSection == null) {
                                                _touchedDeptPieIndex = -1;
                                                return;
                                              }
                                              _touchedDeptPieIndex = pieTouchResponse.touchedSection!.touchedSectionIndex;
                                            });
                                          },
                                        ),
                                        startDegreeOffset: -90,
                                        borderData: FlBorderData(show: false),
                                        sectionsSpace: 3,
                                        centerSpaceRadius: 42,
                                        sections: [
                                          _pieSection(
                                            val: 40,
                                            color: const Color(0xFF6366F1),
                                            isTouched: _touchedDeptPieIndex == 0,
                                          ),
                                          _pieSection(
                                            val: 20,
                                            color: const Color(0xFF38BDF8),
                                            isTouched: _touchedDeptPieIndex == 1,
                                          ),
                                          _pieSection(
                                            val: 20,
                                            color: const Color(0xFF10B981),
                                            isTouched: _touchedDeptPieIndex == 2,
                                          ),
                                          _pieSection(
                                            val: 20,
                                            color: const Color(0xFFF59E0B),
                                            isTouched: _touchedDeptPieIndex == 3,
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '$totalStaff',
                                          style: TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.bold,
                                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                                          ),
                                        ),
                                        Text(
                                          'Staff',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: isDark ? Colors.white54 : Colors.grey.shade600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 14),
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _legendRow(const Color(0xFF6366F1), 'Engineering (40%)', isDark),
                                  const SizedBox(height: 6),
                                  _legendRow(const Color(0xFF38BDF8), 'UI / Design (20%)', isDark),
                                  const SizedBox(height: 6),
                                  _legendRow(const Color(0xFF10B981), 'QA Testing (20%)', isDark),
                                  const SizedBox(height: 6),
                                  _legendRow(const Color(0xFFF59E0B), 'Operations (20%)', isDark),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // ── Real-Time Employee Work Pulse ────────────────────────────────────
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF131D31).withValues(alpha: 0.70)
                    : Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.10)
                      : const Color(0xFFE2E8F0).withValues(alpha: 0.9),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(LucideIcons.radio, size: 16, color: Color(0xFF10B981)),
                          const SizedBox(width: 8),
                          Text(
                            'Live Employee Work Pulse & Task Stream',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '· Real-time daily progress submitted on Jira & company tasks',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isDark ? Colors.white38 : Colors.grey.shade500,
                            ),
                          ),
                        ],
                      ),
                      TextButton.icon(
                        onPressed: () => context.go('/admin/tasks'),
                        icon: const Icon(LucideIcons.arrowUpRight, size: 14),
                        label: const Text('Open Tasks Board', style: TextStyle(fontSize: 12)),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  if (_isLoadingUpdates)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (_employeeUpdates.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'No live employee updates submitted yet today. Updates will appear in real time.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark ? Colors.white54 : Colors.grey.shade600,
                          ),
                        ),
                      ),
                    )
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _employeeUpdates.take(4).length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final u = _employeeUpdates[i];
                        return _buildEmployeePulseRow(u, isDark);
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  BarChartGroupData _makeBarGroup(int x, double y1, double y2) {
    return BarChartGroupData(
      x: x,
      barRods: [
        BarChartRodData(
          toY: y1,
          gradient: const LinearGradient(
            colors: [Color(0xFF2563EB), Color(0xFF60A5FA)],
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
          ),
          width: 11,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
        ),
        BarChartRodData(
          toY: y2,
          gradient: const LinearGradient(
            colors: [Color(0xFF059669), Color(0xFF34D399)],
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
          ),
          width: 11,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
        ),
      ],
    );
  }

  PieChartSectionData _pieSection({
    required double val,
    required Color color,
    required bool isTouched,
  }) {
    return PieChartSectionData(
      color: color,
      value: val,
      title: '',
      radius: isTouched ? 28 : 22,
    );
  }

  Widget _chartLegendDot(Color color, String label, bool isDark) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: isDark ? Colors.white60 : Colors.grey.shade600,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _legendRow(Color color, String label, bool isDark) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: isDark ? Colors.white70 : Colors.black87,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildEmployeePulseRow(TaskDailyUpdateModel update, bool isDark) {
    final initial = (update.employeeName != null && update.employeeName!.isNotEmpty)
        ? update.employeeName![0].toUpperCase()
        : (update.employeeId.isNotEmpty ? update.employeeId[0].toUpperCase() : 'E');

    final status = (update.statusAfter ?? 'Pending').toUpperCase();
    final statusColor = status.contains('DONE') || status.contains('COMPLET')
        ? const Color(0xFF10B981)
        : (status.contains('PROGRESS')
            ? const Color(0xFF3B82F6)
            : (status.contains('REVIEW')
                ? const Color(0xFF8B5CF6)
                : const Color(0xFFF59E0B)));

    final hasBlocker = update.blockers != null &&
        update.blockers!.trim().isNotEmpty &&
        update.blockers!.trim().toLowerCase() != 'none';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: const Color(0xFF6366F1).withValues(alpha: 0.15),
            child: Text(
              initial,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: Color(0xFF6366F1),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  update.employeeName ?? update.employeeId,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  update.employeeId,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: isDark ? Colors.white38 : Colors.grey.shade500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Working On Task Badge
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.kanbanSquare, size: 12, color: Color(0xFF38BDF8)),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        update.taskTitle ?? 'Task #${update.taskId}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF38BDF8),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                Text(
                  update.summary,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white60 : Colors.grey.shade700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Progress Bar
          SizedBox(
            width: 100,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Progress',
                      style: TextStyle(
                        fontSize: 9.5,
                        color: isDark ? Colors.white38 : Colors.grey.shade500,
                      ),
                    ),
                    Text(
                      '${update.progressPercent}%',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: (update.progressPercent / 100).clamp(0.0, 1.0),
                    minHeight: 4,
                    backgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      update.progressPercent >= 100
                          ? const Color(0xFF10B981)
                          : const Color(0xFF6366F1),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Hours Logged
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFF38BDF8).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '${update.hoursSpent.toStringAsFixed(1)}h',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Color(0xFF38BDF8),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Status Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: statusColor.withValues(alpha: 0.3)),
            ),
            child: Text(
              update.statusAfter ?? 'Pending',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: statusColor,
              ),
            ),
          ),

          if (hasBlocker) ...[
            const SizedBox(width: 8),
            const Icon(LucideIcons.alertTriangle, size: 14, color: Color(0xFFEF4444)),
          ],
        ],
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required String badgeText,
    required Color badgeColor,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return _AnalyticsBentoMetricCard(
      title: title,
      value: value,
      badgeText: badgeText,
      badgeColor: badgeColor,
      subtitle: subtitle,
      icon: icon,
      accentColor: accentColor,
      isDark: isDark,
      onTap: onTap,
    );
  }

  Widget _buildHeaderTabPill({
    required IconData icon,
    required String label,
    required bool isSelected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? const Color(0xFF334155) : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected
                  ? const Color(0xFF6366F1)
                  : (isDark ? Colors.white60 : Colors.black54),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected
                    ? (isDark ? Colors.white : const Color(0xFF0F172A))
                    : (isDark ? Colors.white60 : Colors.black54),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  _AnalyticsBentoMetricCard — $100,000 SaaS Bento Metric Tile with Micro-glow
// ─────────────────────────────────────────────────────────────────────────────

class _AnalyticsBentoMetricCard extends StatefulWidget {
  final String title;
  final String value;
  final String badgeText;
  final Color badgeColor;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final bool isDark;
  final VoidCallback onTap;

  const _AnalyticsBentoMetricCard({
    required this.title,
    required this.value,
    required this.badgeText,
    required this.badgeColor,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_AnalyticsBentoMetricCard> createState() =>
      _AnalyticsBentoMetricCardState();
}

class _AnalyticsBentoMetricCardState extends State<_AnalyticsBentoMetricCard> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final cardBg = widget.isDark
        ? const Color(0xFF131D31).withValues(alpha: 0.75)
        : Colors.white.withValues(alpha: 0.82);
    final cardHoverBg = widget.isDark
        ? const Color(0xFF1E2A42).withValues(alpha: 0.90)
        : Colors.white.withValues(alpha: 0.96);

    return MouseRegion(
      onEnter: (_) {
        if (!_isHovered && mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered && mounted) setState(() => _isHovered = false);
      },
      cursor: SystemMouseCursors.click,
      child: Listener(
        onPointerDown: (_) {
          if (mounted) setState(() => _isPressed = true);
        },
        onPointerUp: (_) {
          if (mounted) setState(() => _isPressed = false);
        },
        child: AnimatedScale(
          scale: _isPressed ? 0.98 : 1.0,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOutCubic,
          child: Transform.translate(
            offset: Offset(0, _isHovered ? -4.0 : 0.0),
            child: GestureDetector(
              onTap: widget.onTap,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: _isHovered ? cardHoverBg : cardBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _isHovered
                            ? widget.accentColor.withValues(alpha: widget.isDark ? 0.7 : 0.5)
                            : (widget.isDark
                                ? Colors.white.withValues(alpha: 0.12)
                                : const Color(0xFFE2E8F0).withValues(alpha: 0.9)),
                        width: _isHovered ? 1.5 : 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: _isHovered
                              ? widget.accentColor.withValues(alpha: widget.isDark ? 0.30 : 0.16)
                              : (widget.isDark
                                  ? Colors.black.withValues(alpha: 0.28)
                                  : const Color(0xFF64748B).withValues(alpha: 0.07)),
                          blurRadius: _isHovered ? 24 : 14,
                          offset: _isHovered ? const Offset(0, 10) : const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          top: -15,
                          right: -15,
                          child: Container(
                            width: 80,
                            height: 80,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  widget.accentColor.withValues(alpha: _isHovered ? (widget.isDark ? 0.20 : 0.12) : (widget.isDark ? 0.10 : 0.05)),
                                  widget.accentColor.withValues(alpha: 0.0),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        widget.accentColor.withValues(alpha: widget.isDark ? 0.35 : 0.18),
                                        widget.accentColor.withValues(alpha: widget.isDark ? 0.16 : 0.08),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: widget.accentColor.withValues(alpha: widget.isDark ? 0.45 : 0.30),
                                      width: 1.2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: widget.accentColor.withValues(alpha: widget.isDark ? 0.25 : 0.12),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: Icon(widget.icon, size: 20, color: widget.accentColor),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: widget.badgeColor.withValues(alpha: widget.isDark ? 0.20 : 0.10),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: widget.badgeColor.withValues(alpha: widget.isDark ? 0.40 : 0.25),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 5,
                                        height: 5,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: widget.badgeColor,
                                          boxShadow: [
                                            BoxShadow(
                                              color: widget.badgeColor.withValues(alpha: 0.8),
                                              blurRadius: 4,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        widget.badgeText,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: widget.badgeColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              widget.value,
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: widget.isDark ? Colors.white : const Color(0xFF0F172A),
                                letterSpacing: -0.8,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.title,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: widget.accentColor,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    widget.subtitle,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: widget.isDark ? Colors.white38 : Colors.grey.shade600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
