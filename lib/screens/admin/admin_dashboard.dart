import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../providers/inquiry_provider.dart';
import '../../providers/projects_provider.dart';
import '../../providers/project_task_provider.dart';
import '../../providers/today_tasks_provider.dart';
import '../../providers/employees_provider.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_motion.dart';
import '../../widgets/dashboard/overview_section.dart';
import '../../widgets/dashboard/today_tasks_section.dart';
import '../../widgets/dashboard/action_center_section.dart';
import '../../widgets/dashboard/recent_activity_section.dart';
import '../../widgets/dashboard/running_projects_section.dart';
import '../../widgets/dashboard/company_analytics_monitoring_section.dart';

class OpenSearchNotification extends Notification {}

class AdminDashboard extends ConsumerStatefulWidget {
  const AdminDashboard({super.key});

  @override
  ConsumerState<AdminDashboard> createState() => _AdminDashboardState();
}

class SearchIntent extends Intent {
  const SearchIntent();
  static const String name = 'SearchIntent';
}

class _AdminDashboardState extends ConsumerState<AdminDashboard> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  String _searchQuery = '';

  final List<Map<String, dynamic>> _navigationSearchItems = [
    {
      'title': 'Dashboard',
      'subtitle': 'Overview & statistics • Click to open',
      'route': '/admin',
      'icon': LucideIcons.layoutDashboard,
    },
    {
      'title': 'Employees',
      'subtitle': 'Manage staff & team members • Click to open',
      'route': '/admin/employees',
      'icon': LucideIcons.users,
    },
    {
      'title': 'Attendance',
      'subtitle': 'Track employee daily attendance • Click to open',
      'route': '/admin/attendance',
      'icon': LucideIcons.calendar,
    },
    {
      'title': 'Leads & Inquiries',
      'subtitle': 'Client inquiries & CRM status • Click to open',
      'route': '/admin/leads',
      'icon': LucideIcons.userCheck,
    },
    {
      'title': 'Tasks & To-Dos',
      'subtitle': 'Project tasks & action items • Click to open',
      'route': '/admin/tasks',
      'icon': LucideIcons.checkSquare,
    },
    {
      'title': 'Payments & Ledger',
      'subtitle': 'Manage client khata & transactions • Click to open',
      'route': '/admin/payments',
      'icon': LucideIcons.creditCard,
    },
    {
      'title': 'Accounting & Finance',
      'subtitle': 'Financial summaries & reports • Click to open',
      'route': '/admin/accounting',
      'icon': LucideIcons.landmark,
    },
    {
      'title': 'Quotations',
      'subtitle': 'Create & export PDF quotes • Click to open',
      'route': '/admin/quotations',
      'icon': LucideIcons.fileText,
    },
    {
      'title': 'Active Projects',
      'subtitle': 'Track software client projects • Click to open',
      'route': '/admin/projects',
      'icon': LucideIcons.briefcase,
    },
    {
      'title': 'Leave Requests',
      'subtitle': 'Approve & track employee leaves • Click to open',
      'route': '/admin/leave-requests',
      'icon': LucideIcons.calendarOff,
    },
    {
      'title': 'Documents & OCR',
      'subtitle': 'Project files & invoices • Click to open',
      'route': '/admin/documents',
      'icon': LucideIcons.folderClosed,
    },
    {
      'title': 'Company Settings',
      'subtitle': 'Theme & platform preferences • Click to open',
      'route': '/admin/settings',
      'icon': LucideIcons.settings,
    },
  ];

  @override
  void initState() {
    super.initState();
    _searchFocusNode.addListener(() {
      setState(() {});
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // ── Data Sources ────────────────────────────────────────────────────────
    final inquiriesAsync = ref.watch(adminInquiriesProvider);
    final projects = ref.watch(dynamicProjectsProvider);
    ref.watch(projectTasksProvider); // keep subscription alive
    final employees = ref.watch(employeesProvider);
    final taskStats = ref.watch(taskStatsProvider);
    final currentUser = ref.watch(currentUserProvider).value;

    // ── Leads Metrics ────────────────────────────────────────────────────────
    int totalLeads = 0;
    int followUpDueCount = 0;
    int hotLeadsCount = 0;
    inquiriesAsync.whenData((inquiries) {
      totalLeads = inquiries.length;
      followUpDueCount = inquiries.where((i) => i.isFollowUpOverdue).length;
      hotLeadsCount = inquiries.where((i) => i.isHot).length;
    });

    // ── Projects Metrics ─────────────────────────────────────────────────────
    final activeProjects =
        projects.where((p) => !p.isArchived).toList();
    final runningProjects = activeProjects
        .where((p) =>
            p.status == 'In Progress' ||
            p.status == 'Running' ||
            p.status == 'Planning')
        .toList();
    final runningCount = runningProjects.length;
    final onTrackCount =
        runningProjects.where((p) => !p.isOverdue && p.daysRemaining > 3).length;
    final overdueCount = runningProjects.where((p) => p.isOverdue).length;

    // ── Employees Metrics ────────────────────────────────────────────────────
    final totalEmployees = employees.length;
    final activeEmployees =
        employees.where((e) => e.status == 'Active').length;
    final inactiveEmployees = totalEmployees - activeEmployees;

    // ── Task Metrics ─────────────────────────────────────────────────────────
    final totalTasks = taskStats.totalCount;
    final completedTasksCount = taskStats.completedCount;
    final pendingTasksCount = taskStats.personalPending + taskStats.assignedPending;

    return Shortcuts(
      shortcuts: {
        LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyK):
            const SearchIntent(),
      },
      child: Actions(
        actions: {
          Intent: CallbackAction<Intent>(
            onInvoke: (Intent intent) {
              if (intent.runtimeType.toString() == 'SearchIntent') {
                _searchFocusNode.requestFocus();
                return null;
              }
              return null;
            },
          ),
        },
        child: PrimaryScrollController(
          controller: _scrollController,
          child: SingleChildScrollView(
            controller: _scrollController,
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── 1. Overview Parent Card (Header + Search + Actions + Cards)
                  StaggeredEntrance(
                    index: 0,
                    child: OverviewSection(
                      // Metric data
                      totalLeads: totalLeads,
                      followUpDueCount: followUpDueCount,
                      hotLeadsCount: hotLeadsCount,
                      runningProjects: runningCount,
                      onTrackProjects: onTrackCount,
                      overdueProjects: overdueCount,
                      totalEmployees: totalEmployees,
                      activeEmployees: activeEmployees,
                      inactiveEmployees: inactiveEmployees,
                      totalTasks: totalTasks,
                      completedTasksCount: completedTasksCount,
                      pendingTasksCount: pendingTasksCount,
                      // User identity
                      currentUser: currentUser,
                      // Search bar passthrough
                      searchController: _searchController,
                      searchFocusNode: _searchFocusNode,
                      searchQuery: _searchQuery,
                      onSearchChanged: (val) {
                        setState(() {
                          _searchQuery = val.toLowerCase().trim();
                        });
                      },
                      onSearchClear: () {
                        _searchController.clear();
                        _searchFocusNode.unfocus();
                        setState(() {
                          _searchQuery = '';
                        });
                      },
                      searchItems: _navigationSearchItems,
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Section Header 1: Business Intelligence & Team Radar
                  _buildSectionHeader(
                    title: 'Business Intelligence & Live Team Radar',
                    badgeText: 'Executive Intelligence',
                    badgeIcon: LucideIcons.barChart2,
                    accentColor: const Color(0xFF6366F1),
                    isDark: isDark,
                  ),

                  // ── 2. Executive Command Center: Monthly Analytics & Workforce Monitoring
                  const StaggeredEntrance(
                    index: 1,
                    child: CompanyAnalyticsMonitoringSection(),
                  ),
                  const SizedBox(height: 28),

                  // Section Header 2: Daily Operations & Task Execution
                  _buildSectionHeader(
                    title: 'Daily Execution & Team Rocks',
                    badgeText: 'Active Operations',
                    badgeIcon: LucideIcons.zap,
                    accentColor: const Color(0xFF10B981),
                    isDark: isDark,
                  ),

                  // ── 3 & 4. Today's Tasks & Action Center ──────────────────
                  StaggeredEntrance(
                    index: 2,
                    child: _buildResponsiveRow(
                      context,
                      const TodayTasksSection(),
                      const ActionCenterSection(),
                      height: 380,
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Section Header 3: Live Audit Stream & Ongoing Projects
                  _buildSectionHeader(
                    title: 'Live Activity & Client Projects',
                    badgeText: 'Live Audit Stream',
                    badgeIcon: LucideIcons.gitCommit,
                    accentColor: const Color(0xFF8B5CF6),
                    isDark: isDark,
                  ),

                  // ── 5 & 6. Recent Activity & Running Projects ─────────────
                  StaggeredEntrance(
                    index: 3,
                    child: _buildResponsiveRow(
                      context,
                      const RecentActivitySection(),
                      const RunningProjectsSection(),
                      height: 420,
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResponsiveRow(
    BuildContext context,
    Widget child1,
    Widget child2, {
    double? height,
  }) {
    final isDesktop = MediaQuery.of(context).size.width > 1000;
    if (isDesktop) {
      Widget row = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: child1),
          const SizedBox(width: 24),
          Expanded(child: child2),
        ],
      );
      if (height != null) {
        return SizedBox(height: height, child: row);
      }
      return row;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [child1, const SizedBox(height: 24), child2],
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required String badgeText,
    required IconData badgeIcon,
    required Color accentColor,
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14.0),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accentColor,
              boxShadow: [
                BoxShadow(
                  color: accentColor.withValues(alpha: 0.8),
                  blurRadius: 6,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            title,
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    accentColor.withValues(alpha: isDark ? 0.35 : 0.20),
                    isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : const Color(0xFFE2E8F0).withValues(alpha: 0.4),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4.5),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: isDark ? 0.16 : 0.08),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: accentColor.withValues(alpha: isDark ? 0.35 : 0.20),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(badgeIcon, size: 12, color: accentColor),
                const SizedBox(width: 5),
                Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
