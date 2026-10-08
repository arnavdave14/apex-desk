import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../theme/app_motion.dart';
import '../../widgets/dashboard_shell.dart' show heroSearchFocusTriggerProvider;
import '../../widgets/dashboard/hero_section.dart';
import '../../widgets/employee/employee_today_tasks_widget.dart';
import '../../widgets/employee/employee_attendance_summary_widget.dart';
import '../../widgets/employee/employee_recent_activity_widget.dart';
import '../../widgets/employee/employee_my_projects_widget.dart';
import '../../widgets/employee/employee_leave_summary_widget.dart';
import '../../widgets/employee/employee_performance_summary_widget.dart';
import '../../widgets/employee/employee_work_status_bar.dart';

class SearchIntent extends Intent {
  const SearchIntent();
}

/// Production-Ready Enterprise Employee Dashboard
/// Clean, productivity-focused workspace with non-duplicated information.
///
/// Layout:
/// 1. Hero Section + Search Bar + Welcome Header (Preserved 100%)
/// 2. Row 1: Today's Tasks | Attendance Summary
/// 3. Row 2: Recent Activity | My Projects
/// 4. Row 3: Leave Summary | Performance Summary
/// 5. Row 4: Employee Work Status Bar (Bottom Summary)
class EmployeeDashboardScreen extends ConsumerStatefulWidget {
  const EmployeeDashboardScreen({super.key});

  @override
  ConsumerState<EmployeeDashboardScreen> createState() =>
      _EmployeeDashboardScreenState();
}

class _EmployeeDashboardScreenState
    extends ConsumerState<EmployeeDashboardScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  String _searchQuery = '';

  final List<Map<String, dynamic>> _navigationSearchItems = [
    {
      'title': 'Dashboard',
      'subtitle': 'Personal workspace overview • Click to open',
      'route': '/employee',
      'icon': LucideIcons.layoutDashboard,
    },
    {
      'title': 'Today Tasks',
      'subtitle': 'Assigned tasks & to-dos • Click to open',
      'route': '/employee/tasks',
      'icon': LucideIcons.checkSquare,
    },
    {
      'title': 'Attendance',
      'subtitle': 'Clock in/out & history • Click to open',
      'route': '/employee/attendance',
      'icon': LucideIcons.clock,
    },
    {
      'title': 'My Projects',
      'subtitle': 'Assigned project timelines • Click to open',
      'route': '/employee/projects',
      'icon': LucideIcons.briefcase,
    },
    {
      'title': 'Employee Leads',
      'subtitle': 'Manage assigned customer leads • Click to open',
      'route': '/employee/leads',
      'icon': LucideIcons.userCheck,
    },
    {
      'title': 'Apply Leave',
      'icon': LucideIcons.calendarOff,
      'subtitle': 'Request & track leaves • Click to open',
      'route': '/employee/leave',
    },
    {
      'title': 'Salary',
      'subtitle': 'View slips & salary breakdown • Click to open',
      'route': '/employee/salary',
      'icon': LucideIcons.banknote,
    },
  ];

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(heroSearchFocusTriggerProvider, (_, __) {
      if (mounted) _searchFocusNode.requestFocus();
    });

    return Shortcuts(
      shortcuts: {
        LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyK):
            const SearchIntent(),
      },
      child: Actions(
        actions: {
          SearchIntent: CallbackAction<SearchIntent>(
            onInvoke: (SearchIntent intent) {
              _searchFocusNode.requestFocus();
              return null;
            },
          ),
        },
        child: SingleChildScrollView(
          controller: _scrollController,
          child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── 1. Hero Section + Search Bar + Welcome Header ──────────
                  StaggeredEntrance(
                    index: 0,
                    child: HeroSection(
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
                  const SizedBox(height: 24),

                  // ── 2. Dashboard Content Grid (Overview Cards Removed) ───────
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isDesktop = constraints.maxWidth > 900;
                      if (isDesktop) {
                        return Column(
                          children: [
                            // Grid Row 1: Today's Tasks | Attendance Summary
                            const StaggeredEntrance(
                              index: 1,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: EmployeeTodayTasksWidget()),
                                  SizedBox(width: 24),
                                  Expanded(
                                    child: EmployeeAttendanceSummaryWidget(),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),

                            // Grid Row 2: Recent Activity | My Projects
                            const StaggeredEntrance(
                              index: 2,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: EmployeeRecentActivityWidget()),
                                  SizedBox(width: 24),
                                  Expanded(child: EmployeeMyProjectsWidget()),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),

                            // Grid Row 3: Leave Summary | Performance Summary
                            const StaggeredEntrance(
                              index: 3,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: EmployeeLeaveSummaryWidget()),
                                  SizedBox(width: 24),
                                  Expanded(
                                    child: EmployeePerformanceSummaryWidget(),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      } else {
                        // Stacked Layout for narrow screens
                        return const Column(
                          children: [
                            StaggeredEntrance(index: 1, child: EmployeeTodayTasksWidget()),
                            SizedBox(height: 20),
                            StaggeredEntrance(index: 2, child: EmployeeAttendanceSummaryWidget()),
                            SizedBox(height: 20),
                            StaggeredEntrance(index: 3, child: EmployeeRecentActivityWidget()),
                            SizedBox(height: 20),
                            StaggeredEntrance(index: 4, child: EmployeeMyProjectsWidget()),
                            SizedBox(height: 20),
                            StaggeredEntrance(index: 5, child: EmployeeLeaveSummaryWidget()),
                            SizedBox(height: 20),
                            StaggeredEntrance(index: 6, child: EmployeePerformanceSummaryWidget()),
                          ],
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 24),

                  // ── 3. Employee Work Status Bar (Bottom Summary) ───────────
                  const StaggeredEntrance(
                    index: 4,
                    child: EmployeeWorkStatusBar(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
  }
}
