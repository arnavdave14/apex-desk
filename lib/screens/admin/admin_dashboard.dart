import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../providers/inquiry_provider.dart';
import '../../providers/projects_provider.dart';
import '../../providers/project_task_provider.dart';
import '../../providers/today_tasks_provider.dart';
import '../../providers/employees_provider.dart';
import '../../widgets/dashboard/hero_section.dart';
import '../../widgets/dashboard/overview_section.dart';
import '../../widgets/dashboard/quick_actions_section.dart';
import '../../widgets/dashboard/today_tasks_section.dart';
import '../../widgets/dashboard/action_center_section.dart';
import '../../widgets/dashboard/recent_activity_section.dart';
import '../../widgets/dashboard/running_projects_section.dart';
import '../../widgets/dashboard/office_status_section.dart';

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
      'subtitle': 'Overview & statistics',
      'route': '/admin',
      'icon': LucideIcons.layoutDashboard,
    },
    {
      'title': 'Employees',
      'subtitle': 'Manage staff & team members',
      'route': '/admin/employees',
      'icon': LucideIcons.users,
    },
    {
      'title': 'Attendance',
      'subtitle': 'Track employee daily attendance',
      'route': '/admin/attendance',
      'icon': LucideIcons.calendar,
    },
    {
      'title': 'Leads & Inquiries',
      'subtitle': 'Client inquiries & CRM status',
      'route': '/admin/leads',
      'icon': LucideIcons.userCheck,
    },
    {
      'title': 'Tasks & To-Dos',
      'subtitle': 'Project tasks & action items',
      'route': '/admin/tasks',
      'icon': LucideIcons.checkSquare,
    },
    {
      'title': 'Payroll & Salary',
      'subtitle': 'Employee salary structures',
      'route': '/admin/payroll',
      'icon': LucideIcons.dollarSign,
    },
    {
      'title': 'Quotation Generator',
      'subtitle': 'Create & export PDF quotes',
      'route': '/admin/quotation-generator',
      'icon': LucideIcons.fileText,
    },
    {
      'title': 'Active Projects',
      'subtitle': 'Track software client projects',
      'route': '/admin/projects',
      'icon': LucideIcons.briefcase,
    },
    {
      'title': 'Company Settings',
      'subtitle': 'Theme & platform preferences',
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

  String getGreeting() {
    final now = DateTime.now().toUtc().add(
      const Duration(hours: 5, minutes: 30),
    );
    var hour = now.hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  @override
  Widget build(BuildContext context) {
    // Fetch real data from providers
    final inquiriesAsync = ref.watch(adminInquiriesProvider);
    final projects = ref.watch(dynamicProjectsProvider);
    ref.watch(projectTasksProvider); // keep subscription alive
    final employees = ref.watch(employeesProvider);

    int totalLeads = 0;
    int pendingFollowUps = 0;
    inquiriesAsync.whenData((inquiries) {
      totalLeads = inquiries.length;
      pendingFollowUps = inquiries.where((i) => i.status == 'Pending').length;
    });

    final runningProjects = projects
        .where((p) => p.status == 'In Progress' || p.status == 'Running')
        .length;

    // Today's Tasks — reactive via taskStatsProvider
    final taskStats = ref.watch(taskStatsProvider);
    final pendingTasksCount =
        taskStats.personalPending + taskStats.assignedPending;
    final completedTasksCount = taskStats.completedCount;

    final totalEmployees = employees.length;
    final presentEmployees = employees
        .where((e) => e.status == 'Active')
        .length;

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
                  // ── Desktop Page Header ───────────────────────────────────
                  HeroSection(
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
                  const SizedBox(height: 24),

                  // ── 1. Overview Cards ─────────────────────────────────────
                  OverviewSection(
                    totalLeads: totalLeads,
                    pendingFollowUps: pendingFollowUps,
                    pendingQuotations: pendingTasksCount,
                    completedTasks: completedTasksCount,
                    runningProjects: runningProjects,
                    totalEmployees: totalEmployees,
                    presentEmployees: presentEmployees,
                    personalPendingCount: taskStats.personalPending,
                    assignedPendingCount: taskStats.assignedPending,
                  ),
                  const SizedBox(height: 24),

                  // ── 2. Quick Actions ──────────────────────────────────────
                  const QuickActionsSection(),
                  const SizedBox(height: 24),

                  // ── 3 & 4. Today's Tasks & Action Center ──────────────────
                  _buildResponsiveRow(
                    context,
                    const TodayTasksSection(),
                    const ActionCenterSection(),
                    height: 380,
                  ),
                  const SizedBox(height: 24),

                  // ── 5 & 6. Recent Activity & Running Projects ─────────────
                  _buildResponsiveRow(
                    context,
                    const RecentActivitySection(),
                    const RunningProjectsSection(),
                    height: 420,
                  ),
                  const SizedBox(height: 24),

                  // ── 7. Office Status ──────────────────────────────────────
                  const OfficeStatusSection(),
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
}
