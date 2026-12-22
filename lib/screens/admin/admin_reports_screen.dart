import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../models/project_model.dart';
import '../../models/project_task_model.dart';
import '../../providers/employees_provider.dart';
import '../../providers/leave_provider.dart';
import '../../providers/project_task_provider.dart';
import '../../providers/projects_provider.dart';
import '../../theme/app_colors.dart';

class AdminReportsScreen extends ConsumerStatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  ConsumerState<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends ConsumerState<AdminReportsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _searchQuery = '';
  final String _selectedDept = 'All';

  final currencyFmt = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹ ',
    decimalDigits: 0,
  );

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _refreshAll() async {
    ref.invalidate(employeesProvider);
    ref.invalidate(projectsProvider);
    ref.invalidate(projectTasksProvider);
    ref.invalidate(adminLeavesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final employees = ref.watch(employeesProvider);
    final projects = ref.watch(projectsProvider).where((p) => p.isRealProject).toList();
    final allTasks = ref.watch(projectTasksProvider);

    // Compute key cross-department metrics
    final totalEmployees = employees.length;
    final clockedInCount = employees.where((e) => e.isClockedIn).length;
    final totalPayroll = employees.fold<double>(0.0, (s, e) => s + e.salary);

    final totalTasks = allTasks.length;
    final completedTasks = allTasks.where((t) => t.isCompleted).length;
    final completionRate = totalTasks > 0 ? (completedTasks / totalTasks * 100) : 0.0;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header Bar ──────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            LucideIcons.barChart3,
                            color: AppColors.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          "Company Reports & Analytics",
                          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                fontSize: 22,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      "Live operational data, team attendance, project execution, and payroll summaries.",
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondaryLight,
                          ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _refreshAll,
                      icon: const Icon(LucideIcons.refreshCw, size: 14),
                      label: const Text('Refresh'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => _printReportSummary(
                        employees: employees,
                        projects: projects,
                        tasks: allTasks,
                        totalPayroll: totalPayroll,
                      ),
                      icon: const Icon(LucideIcons.printer, size: 14),
                      label: const Text('Export / Print Report'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ── Top KPI Stat Cards ───────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                final isNarrow = constraints.maxWidth < 900;
                return Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  children: [
                    _buildKpiCard(
                      title: "Today's Attendance",
                      value: "$clockedInCount / $totalEmployees",
                      subtitle: totalEmployees > 0
                          ? "${((clockedInCount / totalEmployees) * 100).toInt()}% Clocked In"
                          : "0%",
                      icon: LucideIcons.userCheck,
                      color: const Color(0xFF10B981),
                      isDark: isDark,
                      width: isNarrow ? constraints.maxWidth / 2 - 8 : (constraints.maxWidth - 42) / 4,
                    ),
                    _buildKpiCard(
                      title: "Task Completion Rate",
                      value: "${completionRate.toInt()}%",
                      subtitle: "$completedTasks of $totalTasks Tasks Done",
                      icon: LucideIcons.checkCircle2,
                      color: const Color(0xFF3B82F6),
                      isDark: isDark,
                      width: isNarrow ? constraints.maxWidth / 2 - 8 : (constraints.maxWidth - 42) / 4,
                    ),
                    _buildKpiCard(
                      title: "Active Projects",
                      value: "${projects.length}",
                      subtitle: "In-flight client deliverables",
                      icon: LucideIcons.briefcase,
                      color: const Color(0xFF8B5CF6),
                      isDark: isDark,
                      width: isNarrow ? constraints.maxWidth / 2 - 8 : (constraints.maxWidth - 42) / 4,
                    ),
                    _buildKpiCard(
                      title: "Monthly Payroll Cost",
                      value: currencyFmt.format(totalPayroll),
                      subtitle: "Across $totalEmployees Active Staff",
                      icon: LucideIcons.indianRupee,
                      color: const Color(0xFFF59E0B),
                      isDark: isDark,
                      width: isNarrow ? constraints.maxWidth / 2 - 8 : (constraints.maxWidth - 42) / 4,
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 18),

          // ── Report Tabs Bar ──────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                ),
              ),
              child: TabBar(
                controller: _tabController,
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: AppColors.primary.withValues(alpha: 0.12),
                ),
                labelColor: AppColors.primary,
                unselectedLabelColor:
                    isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                tabs: const [
                  Tab(icon: Icon(LucideIcons.calendarCheck, size: 16), text: "Attendance & Punctuality"),
                  Tab(icon: Icon(LucideIcons.kanban, size: 16), text: "Projects & Tasks"),
                  Tab(icon: Icon(LucideIcons.users, size: 16), text: "Team Performance"),
                  Tab(icon: Icon(LucideIcons.wallet, size: 16), text: "Payroll & Compensation"),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // ── Active Report Content View ───────────────────────────────
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildAttendanceReportTab(employees, isDark),
                _buildProjectsReportTab(projects, allTasks, isDark),
                _buildPerformanceReportTab(employees, allTasks, isDark),
                _buildPayrollReportTab(employees, totalPayroll, isDark),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── KPI Card Widget ──────────────────────────────────────────────
  Widget _buildKpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    required bool isDark,
    required double width,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── 1. Attendance & Punctuality Report Tab ─────────────────────────
  Widget _buildAttendanceReportTab(List<EmployeeModel> employees, bool isDark) {
    final filtered = employees.where((e) {
      if (_selectedDept != 'All' && e.department != _selectedDept) return false;
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        if (!e.name.toLowerCase().contains(q) &&
            !e.employeeId.toLowerCase().contains(q) &&
            !e.department.toLowerCase().contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Employee Attendance Roster (${filtered.length} Staff)",
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                SizedBox(
                  width: 260,
                  height: 38,
                  child: TextField(
                    onChanged: (v) => setState(() => _searchQuery = v.trim()),
                    decoration: InputDecoration(
                      hintText: "Search employee or ID...",
                      hintStyle: const TextStyle(fontSize: 12),
                      prefixIcon: const Icon(LucideIcons.search, size: 14),
                      contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text("No employee records match the filters."))
                  : SingleChildScrollView(
                      child: Table(
                        columnWidths: const {
                          0: FlexColumnWidth(2.5),
                          1: FlexColumnWidth(1.8),
                          2: FlexColumnWidth(1.4),
                          3: FlexColumnWidth(1.5),
                          4: FlexColumnWidth(1.8),
                        },
                        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                        children: [
                          TableRow(
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF0F172A).withValues(alpha: 0.6)
                                  : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            children: const [
                              Padding(
                                padding: EdgeInsets.all(12),
                                child: Text("Employee", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              ),
                              Padding(
                                padding: EdgeInsets.all(12),
                                child: Text("Department & Role", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              ),
                              Padding(
                                padding: EdgeInsets.all(12),
                                child: Text("Daily Shift", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              ),
                              Padding(
                                padding: EdgeInsets.all(12),
                                child: Text("Today's Status", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              ),
                              Padding(
                                padding: EdgeInsets.all(12),
                                child: Text("Joined On", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              ),
                            ],
                          ),
                          ...filtered.map((e) {
                            return TableRow(
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                                  ),
                                ),
                              ),
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 16,
                                        backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                                        child: Text(
                                          e.name.isNotEmpty ? e.name[0].toUpperCase() : '?',
                                          style: const TextStyle(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            e.name,
                                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                          ),
                                          Text(
                                            e.employeeId.isNotEmpty ? e.employeeId : e.id,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: isDark ? Colors.white54 : const Color(0xFF64748B),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(e.department, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                                      Text(
                                        e.designation.isNotEmpty ? e.designation : e.role,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: isDark ? Colors.white54 : const Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Text("${e.targetHours.toStringAsFixed(1)} hrs/day", style: const TextStyle(fontSize: 12)),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: e.isClockedIn
                                          ? const Color(0xFF10B981).withValues(alpha: 0.15)
                                          : (e.status == 'On Leave'
                                              ? const Color(0xFFF59E0B).withValues(alpha: 0.15)
                                              : Colors.grey.withValues(alpha: 0.15)),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 6,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: e.isClockedIn
                                                ? const Color(0xFF10B981)
                                                : (e.status == 'On Leave'
                                                    ? const Color(0xFFF59E0B)
                                                    : Colors.grey),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          e.isClockedIn
                                              ? "Clocked In"
                                              : (e.status == 'On Leave' ? "On Leave" : "Out of Office"),
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: e.isClockedIn
                                                ? const Color(0xFF10B981)
                                                : (e.status == 'On Leave'
                                                    ? const Color(0xFFF59E0B)
                                                    : Colors.grey),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Text(
                                    DateFormat('dd MMM yyyy').format(e.joinDate),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            );
                          }),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ── 2. Projects & Tasks Execution Report Tab ──────────────────────
  Widget _buildProjectsReportTab(
    List<ProjectModel> projects,
    List<ProjectTask> allTasks,
    bool isDark,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Project Health & Deliverable Status (${projects.length} Projects)",
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                Text(
                  "Total Tasks in Ecosystem: ${allTasks.length}",
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: projects.isEmpty
                  ? const Center(child: Text("No projects configured."))
                  : ListView.separated(
                      itemCount: projects.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (ctx, i) {
                        final p = projects[i];
                        final pTasks = allTasks.where((t) => t.projectId == p.id).toList();
                        final doneTasks = pTasks.where((t) => t.isCompleted).length;
                        final inProgTasks = pTasks.where((t) => t.isInProgress).length;
                        final pendingTasks = pTasks.where((t) => t.isPending).length;
                        final progress = pTasks.isNotEmpty ? (doneTasks / pTasks.length * 100) : p.progress;

                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      p.name,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      p.status,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Text(
                                    "${progress.toInt()}% Done",
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: progress >= 100 ? const Color(0xFF10B981) : AppColors.primary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: (progress / 100).clamp(0.0, 1.0),
                                  minHeight: 6,
                                  backgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    progress >= 100 ? const Color(0xFF10B981) : AppColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Text(
                                    "Tasks: ${pTasks.length} total • ",
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: isDark ? Colors.white60 : const Color(0xFF64748B),
                                    ),
                                  ),
                                  Text(
                                    "$doneTasks Completed",
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF10B981),
                                    ),
                                  ),
                                  Text(
                                    " • $inProgTasks In Progress",
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF3B82F6),
                                    ),
                                  ),
                                  Text(
                                    " • $pendingTasks Pending",
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFFF59E0B),
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    "Team: ${p.members.length} Assigned Members",
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: isDark ? Colors.white60 : const Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ── 3. Team Performance & Workload Tab ────────────────────────────
  Widget _buildPerformanceReportTab(
    List<EmployeeModel> employees,
    List<ProjectTask> allTasks,
    bool isDark,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Employee Workload & Task Execution Matrix",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView.separated(
                itemCount: employees.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (ctx, i) {
                  final e = employees[i];
                  final empTasks = allTasks.where((t) {
                    final assigned = (t.assignedEmployeeName ?? t.assignedTo).trim().toLowerCase();
                    return assigned == e.name.trim().toLowerCase() ||
                        assigned == e.employeeId.trim().toLowerCase() ||
                        assigned == e.id;
                  }).toList();

                  final done = empTasks.where((t) => t.isCompleted).length;
                  final inProgress = empTasks.where((t) => t.isInProgress).length;
                  final pending = empTasks.where((t) => t.isPending).length;
                  final rate = empTasks.isNotEmpty ? (done / empTasks.length * 100) : 0.0;

                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                          child: Text(
                            e.name.isNotEmpty ? e.name[0].toUpperCase() : '?',
                            style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(e.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                              Text(
                                "${e.employeeId} • ${e.department} (${e.role})",
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Row(
                            children: [
                              _buildMiniBadge("Total: ${empTasks.length}", isDark ? Colors.white12 : const Color(0xFFE2E8F0), isDark ? Colors.white : const Color(0xFF0F172A)),
                              const SizedBox(width: 6),
                              _buildMiniBadge("Done: $done", const Color(0xFF10B981).withValues(alpha: 0.15), const Color(0xFF10B981)),
                              const SizedBox(width: 6),
                              _buildMiniBadge("Doing: $inProgress", const Color(0xFF3B82F6).withValues(alpha: 0.15), const Color(0xFF3B82F6)),
                              const SizedBox(width: 6),
                              _buildMiniBadge("Pending: $pending", const Color(0xFFF59E0B).withValues(alpha: 0.15), const Color(0xFFF59E0B)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              "${rate.toInt()}% Completed",
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: rate >= 75 ? const Color(0xFF10B981) : AppColors.primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SizedBox(
                              width: 80,
                              child: LinearProgressIndicator(
                                value: empTasks.isNotEmpty ? (done / empTasks.length) : 0.0,
                                minHeight: 4,
                                backgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  rate >= 75 ? const Color(0xFF10B981) : AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniBadge(String text, Color bg, Color textCol) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(
        text,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: textCol),
      ),
    );
  }

  // ── 4. Payroll & Compensation Report Tab ──────────────────────────
  Widget _buildPayrollReportTab(
    List<EmployeeModel> employees,
    double totalPayroll,
    bool isDark,
  ) {
    final deptTotals = <String, double>{};
    for (final e in employees) {
      final d = e.department.isNotEmpty ? e.department : 'General';
      deptTotals[d] = (deptTotals[d] ?? 0.0) + e.salary;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Monthly Payroll & Compensation Roll",
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Total Monthly Obligation: ${currencyFmt.format(totalPayroll)} (Annual: ${currencyFmt.format(totalPayroll * 12)})",
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white60 : const Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.coins, size: 14, color: Color(0xFFD97706)),
                      const SizedBox(width: 6),
                      Text(
                        "${currencyFmt.format(totalPayroll)} / month",
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFD97706),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Department summaries
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: deptTotals.entries.map((entry) {
                  return Container(
                    margin: const EdgeInsets.only(right: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Text("${entry.key}: ", style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11.5)),
                        Text(
                          currencyFmt.format(entry.value),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: AppColors.primary),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),

            // Employee Salary Table
            Expanded(
              child: SingleChildScrollView(
                child: Table(
                  columnWidths: const {
                    0: FlexColumnWidth(2.5),
                    1: FlexColumnWidth(1.8),
                    2: FlexColumnWidth(1.8),
                    3: FlexColumnWidth(1.5),
                    4: FlexColumnWidth(1.4),
                  },
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  children: [
                    TableRow(
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A).withValues(alpha: 0.6) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      children: const [
                        Padding(
                          padding: EdgeInsets.all(12),
                          child: Text("Employee", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                        Padding(
                          padding: EdgeInsets.all(12),
                          child: Text("Department", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                        Padding(
                          padding: EdgeInsets.all(12),
                          child: Text("Monthly Salary", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                        Padding(
                          padding: EdgeInsets.all(12),
                          child: Text("Annual CTC", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                        Padding(
                          padding: EdgeInsets.all(12),
                          child: Text("Status", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                      ],
                    ),
                    ...employees.map((e) {
                      return TableRow(
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                            ),
                          ),
                        ),
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(e.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                Text(
                                  e.employeeId.isNotEmpty ? e.employeeId : e.id,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(e.department, style: const TextStyle(fontSize: 12)),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              currencyFmt.format(e.salary),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF10B981)),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              currencyFmt.format(e.salary * 12),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              e.status,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: e.status == 'Active' ? const Color(0xFF10B981) : Colors.orange,
                              ),
                            ),
                          ),
                        ],
                      );
                    }),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── PDF Print Functionality ──────────────────────────────────────
  Future<void> _printReportSummary({
    required List<EmployeeModel> employees,
    required List<ProjectModel> projects,
    required List<ProjectTask> tasks,
    required double totalPayroll,
  }) async {
    final doc = pw.Document();
    final now = DateTime.now();
    final dateStr = DateFormat('dd MMMM yyyy').format(now);

    final completedTasks = tasks.where((t) => t.isCompleted).length;
    final inProgressTasks = tasks.where((t) => t.isInProgress).length;
    final clockedIn = employees.where((e) => e.isClockedIn).length;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context ctx) {
          return [
            pw.Header(
              level: 0,
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text("ApexDesk Enterprise - Executive Operational Report",
                          style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                      pw.SizedBox(height: 4),
                      pw.Text("Generated on: $dateStr", style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                    ],
                  ),
                  pw.Text("CONFIDENTIAL", style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.red700)),
                ],
              ),
            ),
            pw.SizedBox(height: 16),

            // Section 1: KPI Overview
            pw.Text("1. Key Operational Metrics", style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 8),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.grey100),
                  children: [
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("Active Employees", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("Clocked In Today", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("Active Projects", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("Total Tasks Done", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("Monthly Payroll", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                  ],
                ),
                pw.TableRow(
                  children: [
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("${employees.length}", style: const pw.TextStyle(fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("$clockedIn (${((clockedIn / (employees.isEmpty ? 1 : employees.length)) * 100).toInt()}%)", style: const pw.TextStyle(fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("${projects.length}", style: const pw.TextStyle(fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("$completedTasks done, $inProgressTasks running (${tasks.isNotEmpty ? (completedTasks / tasks.length * 100).toInt() : 0}%)", style: const pw.TextStyle(fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("INR ${totalPayroll.toStringAsFixed(0)}", style: const pw.TextStyle(fontSize: 9))),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 16),

            // Section 2: Projects Overview
            pw.Text("2. Project Status & Deliverables", style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 8),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.grey100),
                  children: [
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("Project Name", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("Status", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("Progress", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("Assigned Team", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                  ],
                ),
                ...projects.map((p) => pw.TableRow(
                      children: [
                        pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(p.name, style: const pw.TextStyle(fontSize: 9))),
                        pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(p.status, style: const pw.TextStyle(fontSize: 9))),
                        pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("${p.progress.toInt()}%", style: const pw.TextStyle(fontSize: 9))),
                        pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("${p.members.length} members", style: const pw.TextStyle(fontSize: 9))),
                      ],
                    )),
              ],
            ),
            pw.SizedBox(height: 16),

            // Section 3: Employee Roster & Payroll
            pw.Text("3. Employee Roster & Compensation Overview", style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 8),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.grey100),
                  children: [
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("Emp ID", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("Name", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("Department", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("Role", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("Monthly Salary", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                    pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("Live Status", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9))),
                  ],
                ),
                ...employees.map((e) => pw.TableRow(
                      children: [
                        pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(e.employeeId.isNotEmpty ? e.employeeId : e.id, style: const pw.TextStyle(fontSize: 9))),
                        pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(e.name, style: const pw.TextStyle(fontSize: 9))),
                        pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(e.department, style: const pw.TextStyle(fontSize: 9))),
                        pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(e.designation.isNotEmpty ? e.designation : e.role, style: const pw.TextStyle(fontSize: 9))),
                        pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text("INR ${e.salary.toStringAsFixed(0)}", style: const pw.TextStyle(fontSize: 9))),
                        pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(e.isClockedIn ? "Clocked In" : "Out of Office", style: const pw.TextStyle(fontSize: 9))),
                      ],
                    )),
              ],
            ),
          ];
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => doc.save(),
      name: 'ApexDesk_Executive_Report_${DateFormat('yyyyMMdd').format(now)}.pdf',
    );
  }
}
