import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';
import '../../models/project_task_model.dart';
import '../../models/project_model.dart';
import '../../models/project_status.dart';
import '../../providers/projects_provider.dart';
import '../../providers/project_task_provider.dart';
import '../../providers/project_chat_provider.dart';
import '../../widgets/project/project_chat_drawer.dart';
import '../../providers/profile_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/impersonation_provider.dart';
import '../../animations/fade_slide_transition.dart';
import '../shared/project_documents_screen.dart';
import '../../providers/document_provider.dart';
import '../../models/user_model.dart';
import '../../providers/employees_provider.dart';
import '../../utils/workspace_utils.dart';
import '../../widgets/common/apex_action_menu.dart';
import '../../widgets/dialogs/employee_profile_modal.dart';
import '../../widgets/premium/toast_service.dart';
import '../../widgets/project/project_kanban_board.dart';
import '../../widgets/project/project_detail_components.dart';
import '../../widgets/project/add_edit_project_task_dialog.dart';

class EmployeeProjectDetailScreen extends ConsumerStatefulWidget {
  final String projectId;
  const EmployeeProjectDetailScreen({super.key, required this.projectId});

  @override
  ConsumerState<EmployeeProjectDetailScreen> createState() =>
      _EmployeeProjectDetailScreenState();
}

class _EmployeeProjectDetailScreenState
    extends ConsumerState<EmployeeProjectDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _showOnlyMyTasksInKanban = true;
  bool _overviewShowOnlyMyTasks = true;

  bool _isLoadingDetails = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDetails();
    });
  }

  Future<void> _loadDetails() async {
    if (!mounted) return;
    setState(() => _isLoadingDetails = true);
    try {
      await ref.read(projectsProvider.notifier).loadProjectDetail(widget.projectId);
    } catch (e) {
      debugPrint('EmployeeProjectDetailScreen._loadDetails error: $e');
    } finally {
      if (mounted) setState(() => _isLoadingDetails = false);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _switchTab(int newIndex) {
    if (_tabController.index != newIndex) {
      _tabController.animateTo(
        newIndex,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOutCubic,
      );
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final impersonation = ref.watch(impersonationProvider);
    final currentUser = ref.watch(currentUserProvider).value;
    final userProfile = ref.watch(profileProvider);

    final employeeName = impersonation.isImpersonating
        ? (impersonation.impersonatedEmployeeName ?? 'Employee')
        : ((currentUser != null && currentUser.name.trim().isNotEmpty)
            ? currentUser.name.trim()
            : (userProfile.name.trim().isNotEmpty ? userProfile.name.trim() : 'Employee'));

    final empId = impersonation.isImpersonating
        ? (impersonation.impersonatedEmployeeId ?? employeeName)
        : ((currentUser != null && currentUser.employeeId != null && currentUser.employeeId!.trim().isNotEmpty)
            ? currentUser.employeeId!.trim()
            : (userProfile.employeeId.trim().isNotEmpty ? userProfile.employeeId.trim() : employeeName));

    final projects = ref.watch(employeeProjectsProvider);
    final allProjects = ref.watch(projectsProvider);
    final project = projects.where((p) => p.id == widget.projectId).firstOrNull ??
        allProjects.where((p) => p.id == widget.projectId).firstOrNull;

    if (project == null) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.folderX, size: 48, color: Colors.grey),
              const SizedBox(height: 12),
              const Text(
                'Project not found or access restricted',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () { if (context.canPop()) context.pop(); },
                icon: const Icon(LucideIcons.arrowLeft, size: 16),
                label: const Text('Back to Projects'),
              ),
            ],
          ),
        ),
      );
    }

    // Uses project-scoped endpoint (GET /core/projects/{id}/tasks) so that
    // "All Tasks" reflects the full authorized project task set for any role.
    // myTasks below remains from the employee-scoped provider (GET /core/tasks).
    final allProjectTasks = ref.watch(projectScopedTasksProvider(widget.projectId));

    final myTasks = ref.watch(
      tasksForEmployeeInProjectProvider((
        projectId: widget.projectId,
        employeeName: employeeName,
      )),
    );

    final doneTasksCount = allProjectTasks.where((t) {
      final s = t.status.toLowerCase();
      return s == 'done' ||
          s == 'completed' ||
          s == 'approved' ||
          t.isCompleted;
    }).length;
    final totalProjectTasks = allProjectTasks.isNotEmpty
        ? allProjectTasks.length
        : project.totalTasks;
    final completedTasks = allProjectTasks.isNotEmpty
        ? doneTasksCount
        : project.completedTasks;
    final myPendingCount = myTasks
        .where((t) =>
            !t.isCompleted &&
            t.status.toLowerCase() != 'done' &&
            t.status.toLowerCase() != 'completed')
        .length;

    final teamCount = project.members.isNotEmpty
        ? project.members.length
        : project.teamMembers.length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header (Back + Title + Badges + Client/Manager + Chat) ──
              _buildHeader(context, isDark, project),
              const SizedBox(height: 18),

              // ── Top Summary Bar (4 Balanced Stat Cards) ──
              _buildSummaryBar(
                isDark,
                project,
                myTasks.length,
                totalProjectTasks,
                completedTasks,
                myPendingCount,
              ),
              const SizedBox(height: 18),

              // ── Style B: Clean Underline Tab Bar with Counter Badges ──
              _buildUnderlineTabBar(
                isDark,
                myTasks.length,
                allProjectTasks.length,
                teamCount,
                ref.watch(projectDocumentListFamily(widget.projectId)).totalCount,
                project,
                employeeName,
                empId,
              ),
              const SizedBox(height: 16),

              // ── Tab Views with Smooth Fade & Glide Transition ──
              AnimatedBuilder(
                animation: _tabController,
                builder: (context, _) {
                  Widget activeTabContent;
                  if (_tabController.index == 0) {
                    activeTabContent = _buildOverviewTab(
                      context,
                      isDark,
                      project,
                      allProjectTasks,
                      myTasks,
                      employeeName,
                      empId,
                    );
                  } else if (_tabController.index == 1) {
                    activeTabContent = _buildMyTasksTab(
                      context,
                      isDark,
                      allProjectTasks,
                      myTasks,
                      employeeName,
                      project,
                      empId,
                    );
                  } else if (_tabController.index == 2) {
                    activeTabContent = _buildTeamMembersTab(context, isDark, project, employeeName, empId);
                  } else {
                    activeTabContent = _buildDocumentsTab(context, isDark, project);
                  }

                  return AnimatedSwitcher(
                    duration: const Duration(milliseconds: 280),
                    reverseDuration: const Duration(milliseconds: 180),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) {
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0.0, 0.018),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      );
                    },
                    child: KeyedSubtree(
                      key: ValueKey<int>(_tabController.index),
                      child: activeTabContent,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Header Widget (Documents button removed as it's now in the tab bar) ───
  Widget _buildHeader(BuildContext context, bool isDark, ProjectModel project) {
    final clientStr = project.clientName.trim();
    final compStr = project.companyName.trim();
    final clientDisplay = clientStr.isNotEmpty
        ? (compStr.isNotEmpty && compStr.toLowerCase() != clientStr.toLowerCase()
            ? '$clientStr ($compStr)'
            : clientStr)
        : (compStr.isNotEmpty ? compStr : 'Internal Project');

    final unreadCount =
        ref.watch(projectUnreadCountProvider(project.numericId)).asData?.value ?? 0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Back Button
        InkWell(
          onTap: () { if (context.canPop()) context.pop(); },
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: isDark ? Colors.white10 : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
              ),
            ),
            child: Icon(
              LucideIcons.arrowLeft,
              size: 18,
              color: isDark ? Colors.white : AppColors.textPrimaryLight,
            ),
          ),
        ),
        const SizedBox(width: 14),

        // Title + Badges + Subtitle
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Row 1: Title + Status Pill + Priority Pill
              Row(
                children: [
                  Flexible(
                    child: Text(
                      project.projectName,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 10),
                  _buildHeaderStatusPill(project.status, isDark),
                ],
              ),
              const SizedBox(height: 5),

              // Row 2: Client info
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.briefcase,
                    size: 13,
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  ),
                  const SizedBox(width: 4.5),
                  Text(
                    'Client: $clientDisplay',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(width: 12),

        // Action Button: Project Chat with unread badge
        _buildChatButton(project, unreadCount, isDark),
      ],
    );
  }

  // ── Header Status Pill ──
  Widget _buildHeaderStatusPill(String status, bool isDark) {
    final color = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.4 : 0.3),
          width: 0.9,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            status,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }


  // ── Project Chat Action Button ──
  Widget _buildChatButton(ProjectModel project, int unreadCount, bool isDark) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => showProjectChatDrawer(context, project, ref: ref),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: isDark ? 0.45 : 0.28),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.25)
                    : Colors.black.withValues(alpha: 0.04),
                blurRadius: 4,
                offset: const Offset(0, 1.5),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.messageSquare,
                  size: 15, color: AppColors.primary),
              const SizedBox(width: 7),
              const Text(
                'Project Chat',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
              if (unreadCount > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: AppColors.error,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$unreadCount',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ─── Summary Bar (4 Balanced Cards) ─────────────────────────
  Widget _buildSummaryBar(
    bool isDark,
    ProjectModel project,
    int myTaskCount,
    int totalProjectTasks,
    int completedTasks,
    int myPendingCount,
  ) {
    final statusColor = _statusColor(project.status);
    final progress = totalProjectTasks > 0
        ? ((completedTasks / totalProjectTasks) * 100.0).clamp(0.0, 100.0)
        : project.calculatedProgress;

    final statusCard = _statCard(
      label: 'Status',
      value: project.status,
      color: statusColor,
      icon: LucideIcons.activity,
      isDark: isDark,
      onTap: () {
        setState(() {
          _showOnlyMyTasksInKanban = false;
          _overviewShowOnlyMyTasks = false;
        });
        _switchTab(1);
      },
    );

    final deadlineCard = _statCard(
      label: 'Deadline',
      value: DateFormat('d MMM yyyy').format(project.deadline),
      subWidget: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: _buildDeadlineBadge(project, isDark),
      ),
      color: project.isOverdue
          ? AppColors.warning
          : const Color(0xFF3B82F6),
      icon: LucideIcons.calendar,
      isDark: isDark,
    );

    final progressCard = _statCard(
      label: 'Overall Progress',
      value: '${progress.toStringAsFixed(0)}%',
      subtitle: totalProjectTasks > 0
          ? '$completedTasks of $totalProjectTasks tasks completed'
          : 'No tasks tracked yet',
      color: AppColors.success,
      icon: LucideIcons.trendingUp,
      isDark: isDark,
      onTap: () {
        setState(() {
          _showOnlyMyTasksInKanban = false;
          _overviewShowOnlyMyTasks = false;
        });
        _switchTab(1);
      },
      subWidget: Container(
        margin: const EdgeInsets.only(top: 6),
        height: 5,
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.grey.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(5),
        ),
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(
            begin: 0.0,
            end: (progress / 100).clamp(0.0, 1.0),
          ),
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          builder: (context, val, _) {
            return FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: val,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.success,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            );
          },
        ),
      ),
    );

    final myTasksCard = _statCard(
      label: 'My Tasks',
      value: '$myTaskCount',
      subtitle: myTaskCount > 0
          ? '$myPendingCount pending · ${myTaskCount - myPendingCount} done'
          : 'No tasks assigned to you',
      color: const Color(0xFF6366F1),
      icon: LucideIcons.listChecks,
      isDark: isDark,
      onTap: () {
        setState(() {
          _showOnlyMyTasksInKanban = true;
          _overviewShowOnlyMyTasks = true;
        });
        _switchTab(1);
      },
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 760) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                statusCard,
                const SizedBox(width: 12),
                deadlineCard,
                const SizedBox(width: 12),
                progressCard,
                const SizedBox(width: 12),
                myTasksCard,
              ],
            ),
          );
        } else {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    statusCard,
                    const SizedBox(width: 12),
                    deadlineCard,
                  ],
                ),
              ),
              const SizedBox(height: 12),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    progressCard,
                    const SizedBox(width: 12),
                    myTasksCard,
                  ],
                ),
              ),
            ],
          );
        }
      },
    );
  }

  Widget _statCard({
    required String label,
    required String value,
    String? subtitle,
    required Color color,
    required IconData icon,
    required bool isDark,
    Widget? subWidget,
    VoidCallback? onTap,
  }) {
    return HoverableStatCard(
      label: label,
      value: value,
      subtitle: subtitle,
      color: color,
      icon: icon,
      isDark: isDark,
      subWidget: subWidget,
      onTap: onTap,
    );
  }

  // ── Deadline Badge ──
  Widget _buildDeadlineBadge(ProjectModel project, bool isDark) {
    final isDone = project.status == 'Done' ||
        project.status == 'Completed' ||
        project.canonicalStatus == ProjectStatus.completed;

    if (isDone) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF064E3B).withValues(alpha: 0.3)
              : const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDark
                ? const Color(0xFF059669).withValues(alpha: 0.4)
                : const Color(0xFFA7F3D0),
            width: 0.8,
          ),
        ),
        child: const Text(
          'Completed',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: Color(0xFF059669),
          ),
        ),
      );
    }

    final days = project.daysRemaining;
    if (days < 0) {
      final overdueDays = days.abs();
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF78350F).withValues(alpha: 0.3)
              : const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDark
                ? const Color(0xFFD97706).withValues(alpha: 0.4)
                : const Color(0xFFFDE68A),
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 5,
              height: 5,
              decoration: const BoxDecoration(
                color: Color(0xFFD97706),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              '${overdueDays}d overdue',
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFFB45309),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: isDark ? Colors.white10 : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
          width: 0.8,
        ),
      ),
      child: Text(
        days == 0
            ? 'Due today'
            : (days == 1 ? '1 day left' : '$days days left'),
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w500,
          color: isDark ? Colors.white70 : const Color(0xFF475569),
        ),
      ),
    );
  }

  // ─── STYLE B: Clean Underline Tab Bar with Counter Badges ────
  Widget _buildUnderlineTabBar(
    bool isDark,
    int myTaskCount,
    int totalProjectTaskCount,
    int teamMemberCount,
    int docCount,
    ProjectModel project,
    String employeeName,
    String employeeId,
  ) {
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
            width: 1.0,
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Left: Scrollable Underline Tab Items
          Flexible(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  UnderlineTabItem(
                    index: 0,
                    label: 'Overview',
                    icon: LucideIcons.layoutDashboard,
                    isActive: _tabController.index == 0,
                    isDark: isDark,
                    onTap: () => _switchTab(0),
                  ),
                  UnderlineTabItem(
                    index: 1,
                    label: 'Tasks',
                    icon: LucideIcons.checkSquare,
                    count: myTaskCount > 0 ? myTaskCount : null,
                    isActive: _tabController.index == 1,
                    isDark: isDark,
                    onTap: () => _switchTab(1),
                  ),
                  UnderlineTabItem(
                    index: 2,
                    label: 'Team Members',
                    icon: LucideIcons.users,
                    count: teamMemberCount,
                    isActive: _tabController.index == 2,
                    isDark: isDark,
                    onTap: () => _switchTab(2),
                  ),
                  UnderlineTabItem(
                    index: 3,
                    label: 'Documents',
                    icon: LucideIcons.fileText,
                    count: docCount,
                    isActive: _tabController.index == 3,
                    isDark: isDark,
                    onTap: () => _switchTab(3),
                  ),
                ],
              ),
            ),
          ),

          // Right: Active Tab Contextual Tool
          _buildRightContextControls(
            isDark,
            project,
            employeeName,
            employeeId,
          ),
        ],
      ),
    );
  }

  Widget _buildRightContextControls(
    bool isDark,
    ProjectModel project,
    String employeeName,
    String employeeId,
  ) {
    if (_tabController.index == 1) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.kanbanSquare,
                size: 13,
                color: isDark ? Colors.white70 : const Color(0xFF475569),
              ),
              const SizedBox(width: 6),
              Text(
                '5-Column Kanban',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),
      );
    } else if (_tabController.index == 3) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          'Project Files',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  /// Authoritative permission check for managing project members and details
  bool _canManageProject(
    ProjectModel project,
    String employeeName,
    String employeeId,
  ) {
    final currentUser = ref.watch(currentUserProvider).value;
    final userRole = currentUser?.role.toLowerCase().trim() ?? '';
    if (userRole == 'admin' ||
        userRole == 'administrator' ||
        userRole == 'superadmin') {
      return true;
    }
    final mgr = project.manager.trim().toLowerCase();
    final mgrId = project.managerId?.trim().toLowerCase() ?? '';
    final eName = employeeName.trim().toLowerCase();
    final eId = employeeId.trim().toLowerCase();
    final cName = currentUser?.name.trim().toLowerCase() ?? '';
    final cId = currentUser?.employeeId?.trim().toLowerCase() ?? '';
    final cUid = currentUser?.uid.trim().toLowerCase() ?? '';

    // Check project manager field (name or ID match)
    if (mgr.isNotEmpty) {
      if (mgr == eName ||
          mgr == eId ||
          mgr == cName ||
          mgr == cId ||
          mgr == cUid) {
        return true;
      }
      if (eName.isNotEmpty &&
          (eName == mgr ||
              eName.startsWith('$mgr ') ||
              mgr.startsWith('$eName ') ||
              eName.contains(mgr))) {
        return true;
      }
      if (cName.isNotEmpty &&
          (cName == mgr ||
              cName.startsWith('$mgr ') ||
              mgr.startsWith('$cName ') ||
              cName.contains(mgr))) {
        return true;
      }
    }

    if (mgrId.isNotEmpty) {
      if (mgrId == eId ||
          mgrId == eName ||
          mgrId == cId ||
          mgrId == cName ||
          mgrId == cUid) {
        return true;
      }
    }

    // Check if user is a member with Manager or Lead role
    return project.members.any((m) {
      final mId = m.employeeId.toLowerCase().trim();
      final mName = m.employeeName.toLowerCase().trim();
      final isMatch = (mId.isNotEmpty &&
              (mId == eId || mId == cId || mId == cUid)) ||
          (mName.isNotEmpty &&
              (mName == eName ||
                  mName == cName ||
                  (eName.isNotEmpty && mName.contains(eName)) ||
                  (cName.isNotEmpty && mName.contains(cName))));
      final r = m.role.toLowerCase();
      return isMatch && (r.contains('manager') || r.contains('lead'));
    });
  }

  // ─── TAB 1: Overview Tab (2-Column Responsive Dashboard) ────
  Widget _buildOverviewTab(
    BuildContext context,
    bool isDark,
    ProjectModel project,
    List<ProjectTask> allProjectTasks,
    List<ProjectTask> myTasks,
    String employeeName,
    String employeeId,
  ) {
    final membersList = project.members.isNotEmpty
        ? project.members
            .map((m) => {'name': m.employeeName, 'role': m.role})
            .toList()
        : project.teamMembers
            .map((name) => {'name': name, 'role': 'Member'})
            .toList();

    return FadeSlideTransition(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= 880;

          final canEdit = _canManageProject(project, employeeName, employeeId);

          final leftColumn = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Description & Goals Card
              _buildDescriptionCard(context, project, isDark, canEdit),
              const SizedBox(height: 16),

              // 2. Task Distribution / Progress Breakdown Card (Linked to My Tasks & Kanban)
              _buildTaskDistributionCard(
                isDark,
                allProjectTasks,
                myTasks,
                project,
                employeeName,
                employeeId,
              ),
              const SizedBox(height: 16),

              // 3. Compact Team Preview Card
              _buildTeamPreviewCard(isDark, membersList, project.manager),
            ],
          );

          final rightColumn = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Project Key Details & Timeline Card
              _buildKeyDetailsCard(project, isDark),
            ],
          );

          if (isDesktop) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: leftColumn),
                const SizedBox(width: 16),
                Expanded(flex: 4, child: rightColumn),
              ],
            );
          } else {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                leftColumn,
                const SizedBox(height: 16),
                rightColumn,
              ],
            );
          }
        },
      ),
    );
  }

  // ── Overview: Project Description Card ──
  Widget _buildDescriptionCard(
    BuildContext context,
    ProjectModel project,
    bool isDark,
    bool canEdit,
  ) {
    final hasDescription = project.description.trim().isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 4,
            offset: const Offset(0, 1),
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
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(LucideIcons.fileText,
                        size: 16, color: AppColors.primary),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Project Description & Goals',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
              if (canEdit)
                Tooltip(
                  message: 'Edit Description',
                  child: InkWell(
                    onTap: () =>
                        _showEditDescriptionDialog(context, isDark, project),
                    borderRadius: BorderRadius.circular(8),
                    hoverColor: isDark
                        ? AppColors.primary.withValues(alpha: 0.15)
                        : AppColors.primary.withValues(alpha: 0.08),
                    child: Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.primary.withValues(alpha: 0.12)
                            : AppColors.primary.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isDark
                              ? AppColors.primaryLight.withValues(alpha: 0.3)
                              : AppColors.primary.withValues(alpha: 0.25),
                          width: 1,
                        ),
                      ),
                      child: Icon(
                        LucideIcons.pencil,
                        size: 14,
                        color: isDark
                            ? AppColors.primaryLight
                            : AppColors.primary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (hasDescription) ...[
            Text(
              'Project Description',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : const Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              project.description.trim(),
              style: TextStyle(
                fontSize: 13.5,
                height: 1.6,
                color: isDark
                    ? AppColors.textSecondaryDark
                    : const Color(0xFF475569),
              ),
            ),
          ] else
            Row(
              children: [
                Text(
                  'No project description added yet.',
                  style: TextStyle(
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                    color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                  ),
                ),
                if (canEdit) ...[
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () =>
                        _showEditDescriptionDialog(context, isDark, project),
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 2),
                      child: Text(
                        'Add description',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? AppColors.primaryLight
                              : AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  void _showEditDescriptionDialog(
    BuildContext context,
    bool isDark,
    ProjectModel project,
  ) {
    final descC = TextEditingController(text: project.description);
    bool isSaving = false;

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(LucideIcons.fileText,
                    size: 20, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              const Text(
                'Edit Project',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Project Description',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: descC,
                  maxLines: 6,
                  minLines: 4,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  decoration: InputDecoration(
                    hintText:
                        'Enter project description, objectives and scope...',
                    hintStyle: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                    ),
                    filled: true,
                    fillColor: isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color:
                            isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color:
                            isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: AppColors.primary,
                        width: 1.5,
                      ),
                    ),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(ctx),
              child: Text(
                'Cancel',
                style: TextStyle(
                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark
                    ? const Color(0xFF0F172A)
                    : const Color(0xFFF1F5F9),
                foregroundColor:
                    isDark ? AppColors.primaryLight : AppColors.primary,
                side: BorderSide(
                  color: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFE2E8F0),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                elevation: 0,
              ),
              onPressed: isSaving
                  ? null
                  : () async {
                      final newDesc = descC.text.trim();
                      setS(() => isSaving = true);
                      try {
                        await ref.read(projectsProvider.notifier).updateProject(
                          project.id,
                          {'description': newDesc},
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          ToastService.show(
                            context,
                            message: 'Project description updated',
                            type: ToastType.success,
                          );
                        }
                      } catch (e) {
                        setS(() => isSaving = false);
                        if (context.mounted) {
                          ToastService.show(
                            context,
                            message: 'Failed to update description: $e',
                            type: ToastType.error,
                          );
                        }
                      }
                    },
              child: isSaving
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(
                            isDark ? AppColors.primaryLight : AppColors.primary),
                      ),
                    )
                  : Text(
                      'Save Changes',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isDark ? AppColors.primaryLight : AppColors.primary,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Overview: Task Distribution Card ──
  Widget _buildTaskDistributionCard(
    bool isDark,
    List<ProjectTask> allTasks,
    List<ProjectTask> myTasks,
    ProjectModel project,
    String employeeName,
    String employeeId,
  ) {
    // If employee has myTasks, default to myTasks, else if empty give option to toggle
    final activeTasks = _overviewShowOnlyMyTasks ? myTasks : allTasks;

    final todoCount = activeTasks.where((t) {
      final s = t.status.toLowerCase();
      return s == 'pending' || s == 'todo' || s == 'to do';
    }).length;
    final inProgCount = activeTasks.where((t) {
      final s = t.status.toLowerCase();
      return s == 'in progress' || s == 'running';
    }).length;
    final reviewCount = activeTasks.where((t) {
      final s = t.status.toLowerCase();
      return s == 'review' || s == 'ready for review';
    }).length;
    final reworkCount = activeTasks.where((t) {
      final s = t.status.toLowerCase();
      return s == 'rework' || s == 'rejected';
    }).length;
    final doneCount = activeTasks.where((t) {
      final s = t.status.toLowerCase();
      return s == 'completed' || s == 'done' || s == 'approved' || t.isCompleted;
    }).length;

    final totalCount = activeTasks.length;

    // Check if personal tasks have any rework item specifically
    final myReworkTasks = myTasks.where((t) => t.status.toLowerCase() == 'rework').toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(LucideIcons.kanbanSquare,
                          size: 16, color: Color(0xFF6366F1)),
                    ),
                    Text(
                      'Task Distribution',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    // Scope Selector Toggle: My Tasks vs All Team Tasks
                    _buildTaskDistributionToggle(
                      isDark,
                      myTasks.length,
                      allTasks.length,
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  setState(() => _showOnlyMyTasksInKanban = _overviewShowOnlyMyTasks);
                  _switchTab(1);
                },
                icon: const Icon(LucideIcons.arrowRight, size: 14),
                label: const Text(
                  'Open Kanban',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 5 Status Counters (Interactive - Tap to jump to Kanban)
          Row(
            children: [
              _buildTaskStatusMiniBox(
                'Pending',
                todoCount,
                const Color(0xFF64748B),
                isDark,
                onTap: () {
                  setState(() => _showOnlyMyTasksInKanban = _overviewShowOnlyMyTasks);
                  _switchTab(1);
                },
              ),
              const SizedBox(width: 8),
              _buildTaskStatusMiniBox(
                'In Progress',
                inProgCount,
                const Color(0xFF3B82F6),
                isDark,
                onTap: () {
                  setState(() => _showOnlyMyTasksInKanban = _overviewShowOnlyMyTasks);
                  _switchTab(1);
                },
              ),
              const SizedBox(width: 8),
              _buildTaskStatusMiniBox(
                'Review',
                reviewCount,
                const Color(0xFF8B5CF6),
                isDark,
                onTap: () {
                  setState(() => _showOnlyMyTasksInKanban = _overviewShowOnlyMyTasks);
                  _switchTab(1);
                },
              ),
              const SizedBox(width: 8),
              _buildTaskStatusMiniBox(
                'Rework',
                reworkCount,
                const Color(0xFFF97316),
                isDark,
                onTap: () {
                  setState(() => _showOnlyMyTasksInKanban = _overviewShowOnlyMyTasks);
                  _switchTab(1);
                },
              ),
              const SizedBox(width: 8),
              _buildTaskStatusMiniBox(
                'Completed',
                doneCount,
                const Color(0xFF10B981),
                isDark,
                onTap: () {
                  setState(() => _showOnlyMyTasksInKanban = _overviewShowOnlyMyTasks);
                  _switchTab(1);
                },
              ),
            ],
          ),

          // Rework Alert Banner (If employee has tasks that need attention)
          if (myReworkTasks.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF97316).withValues(alpha: isDark ? 0.18 : 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFF97316).withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.alertTriangle, size: 16, color: Color(0xFFF97316)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${myReworkTasks.length} task(s) marked for Rework by admin. Please review notes and update.',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFF97316),
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      setState(() => _showOnlyMyTasksInKanban = true);
                      _switchTab(1);
                    },
                    borderRadius: BorderRadius.circular(6),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Text(
                        'View & Fix →',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFF97316),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (totalCount > 0) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: SizedBox(
                height: 5,
                child: Row(
                  children: [
                    if (doneCount > 0)
                      Expanded(
                        flex: doneCount,
                        child: Container(color: const Color(0xFF10B981)),
                      ),
                    if (reviewCount > 0)
                      Expanded(
                        flex: reviewCount,
                        child: Container(color: const Color(0xFF8B5CF6)),
                      ),
                    if (reworkCount > 0)
                      Expanded(
                        flex: reworkCount,
                        child: Container(color: const Color(0xFFF97316)),
                      ),
                    if (inProgCount > 0)
                      Expanded(
                        flex: inProgCount,
                        child: Container(color: const Color(0xFF3B82F6)),
                      ),
                    if (todoCount > 0)
                      Expanded(
                        flex: todoCount,
                        child: Container(
                          color: isDark
                              ? Colors.white24
                              : const Color(0xFFCBD5E1),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ] else if (_overviewShowOnlyMyTasks) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.info, size: 16, color: isDark ? Colors.white54 : const Color(0xFF64748B)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No tasks assigned to you yet. You can create a new task or explore team tasks.',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => _showAddProjectTaskDialog(
                      context,
                      isDark,
                      project,
                      employeeName,
                      employeeId,
                    ),
                    icon: const Icon(LucideIcons.plus, size: 13),
                    label: const Text('Add Task', style: TextStyle(fontSize: 11.5)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      side: BorderSide(color: AppColors.primary.withValues(alpha: 0.3)),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: 12),
            Text(
              'No tasks created in this project yet. Team tasks will appear here.',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white38 : Colors.grey.shade500,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTaskStatusMiniBox(
    String label,
    int count,
    Color color,
    bool isDark, {
    VoidCallback? onTap,
  }) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          hoverColor: color.withValues(alpha: isDark ? 0.18 : 0.08),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.12 : 0.06),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: color.withValues(alpha: isDark ? 0.25 : 0.18),
                width: 1,
              ),
            ),
            child: Column(
              children: [
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTaskDistributionToggle(
    bool isDark,
    int myTasksCount,
    int allTasksCount,
  ) {
    return Container(
      height: 32,
      width: 224,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
        ),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: _overviewShowOnlyMyTasks
                ? Alignment.centerLeft
                : Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1.0,
              child: Container(
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.primary.withValues(alpha: 0.22)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isDark
                        ? AppColors.primary.withValues(alpha: 0.4)
                        : AppColors.primary.withValues(alpha: 0.2),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? Colors.black.withValues(alpha: 0.3)
                          : Colors.black.withValues(alpha: 0.05),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () {
                    if (!_overviewShowOnlyMyTasks) {
                      setState(() {
                        _overviewShowOnlyMyTasks = true;
                        _showOnlyMyTasksInKanban = true;
                      });
                    }
                  },
                  borderRadius: BorderRadius.circular(18),
                  child: Center(
                    child: Text(
                      'My Tasks ($myTasksCount)',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: _overviewShowOnlyMyTasks
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _overviewShowOnlyMyTasks
                            ? (isDark ? AppColors.primaryLight : AppColors.primary)
                            : (isDark ? Colors.white60 : const Color(0xFF64748B)),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  onTap: () {
                    if (_overviewShowOnlyMyTasks) {
                      setState(() {
                        _overviewShowOnlyMyTasks = false;
                        _showOnlyMyTasksInKanban = false;
                      });
                    }
                  },
                  borderRadius: BorderRadius.circular(18),
                  child: Center(
                    child: Text(
                      'All Tasks ($allTasksCount)',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: !_overviewShowOnlyMyTasks
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: !_overviewShowOnlyMyTasks
                            ? (isDark ? AppColors.primaryLight : AppColors.primary)
                            : (isDark ? Colors.white60 : const Color(0xFF64748B)),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Overview: Team Preview Card ──
  Widget _buildTeamPreviewCard(
    bool isDark,
    List<Map<String, String>> membersList,
    String managerName,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(LucideIcons.users,
                        size: 16, color: Color(0xFF10B981)),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Team Members (${membersList.length})',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
              TextButton.icon(
                onPressed: () => _switchTab(2),
                icon: const Icon(LucideIcons.arrowRight, size: 14),
                label: const Text(
                  'View Team',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (membersList.isEmpty)
            Text(
              managerName.isNotEmpty
                  ? 'Manager assigned: $managerName · No additional members registered yet.'
                  : 'No team members registered yet.',
              style: TextStyle(
                fontSize: 12.5,
                fontStyle: FontStyle.italic,
                color: isDark ? Colors.white38 : Colors.grey.shade500,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: membersList.map((m) {
                final name = m['name'] ?? '';
                final role = m['role'] ?? 'Member';
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 10,
                        backgroundColor:
                            AppColors.primary.withValues(alpha: 0.2),
                        child: Text(
                          (name.isNotEmpty ? name[0] : '?').toUpperCase(),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        name,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '• $role',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: isDark ? Colors.white38 : Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  // ── Overview: Right Column Key Details Card ──
  Widget _buildKeyDetailsCard(ProjectModel project, bool isDark) {
    final clientStr = project.clientName.trim();
    final compStr = project.companyName.trim();
    final clientDisplay = clientStr.isNotEmpty
        ? (compStr.isNotEmpty && compStr.toLowerCase() != clientStr.toLowerCase()
            ? '$clientStr ($compStr)'
            : clientStr)
        : (compStr.isNotEmpty ? compStr : 'Internal Project');

    // Derive effective manager with fallback to team member PM role
    final pmFallback = project.manager.trim().isEmpty
        ? project.members.where((m) =>
            m.role.toLowerCase().contains('manager') ||
            m.role.toLowerCase() == 'project manager').firstOrNull
        : null;
    final effectiveMgr = project.manager.trim().isNotEmpty
        ? project.manager.trim()
        : (pmFallback?.employeeName.trim().isNotEmpty == true ? pmFallback!.employeeName.trim() : '');
    final mgrRole = pmFallback?.role ?? (project.manager.trim().isNotEmpty ? 'Project Manager' : '');
    final managerName = effectiveMgr.isNotEmpty
        ? (mgrRole.isNotEmpty ? '$effectiveMgr ($mgrRole)' : effectiveMgr)
        : 'Unassigned';

    final totalDays = project.deadline.difference(project.startDate).inDays;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(LucideIcons.info,
                    size: 16, color: Color(0xFF0284C7)),
              ),
              const SizedBox(width: 10),
              Text(
                'Project Information',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          _buildInfoRow(
            icon: LucideIcons.briefcase,
            label: 'Client',
            value: clientDisplay,
            isDark: isDark,
          ),
          const Divider(height: 20),
          _buildInfoRow(
            icon: LucideIcons.building2,
            label: 'Company',
            value: compStr.isNotEmpty ? compStr : '-',
            isDark: isDark,
          ),
          const Divider(height: 20),
          _buildInfoRow(
            icon: LucideIcons.userCheck,
            label: 'Project Manager',
            value: managerName,
            isDark: isDark,
          ),
          const Divider(height: 20),
          _buildInfoRow(
            icon: LucideIcons.calendarCheck,
            label: 'Start Date',
            value: DateFormat('d MMM yyyy').format(project.startDate),
            isDark: isDark,
          ),
          const Divider(height: 20),
          _buildInfoRow(
            icon: LucideIcons.calendar,
            label: 'Target Deadline',
            value: DateFormat('d MMM yyyy').format(project.deadline),
            badge: _buildDeadlineBadge(project, isDark),
            isDark: isDark,
          ),
          const Divider(height: 20),
          _buildInfoRow(
            icon: LucideIcons.timer,
            label: 'Duration',
            value: totalDays > 0 ? '$totalDays days' : 'Ongoing',
            isDark: isDark,
          ),
          const SizedBox(height: 20),

          // Quick Action Pill Buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => showProjectChatDrawer(context, project, ref: ref),
                  icon: const Icon(LucideIcons.messageSquare, size: 14),
                  label: const Text(
                    'Chat',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _switchTab(3),
                  icon: const Icon(LucideIcons.fileText, size: 14),
                  label: const Text(
                    'Documents',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
    Widget? badge,
    required bool isDark,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 140,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w400,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 8),
                badge,
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ─── TAB 2: Tasks Tab (5-Column Kanban Board) ───────────────
  Widget _buildMyTasksTab(
    BuildContext context,
    bool isDark,
    List<ProjectTask> allTasks,
    List<ProjectTask> myTasks,
    String employeeName,
    ProjectModel project,
    String employeeId,
  ) {
    final mgr = project.manager.trim().toLowerCase();
    final mgrId = project.managerId?.trim().toLowerCase() ?? '';
    final eName = employeeName.trim().toLowerCase();
    final eId = employeeId.trim().toLowerCase();

    final isProjectManager = (mgr.isNotEmpty && (mgr == eName || mgr == eId)) ||
        (mgrId.isNotEmpty && (mgrId == eId || mgrId == eName)) ||
        project.members.any((m) =>
            (m.employeeId.toLowerCase() == eId || m.employeeName.toLowerCase() == eName) &&
            (m.role.toLowerCase().contains('manager') || m.role.toLowerCase().contains('lead')));

    final activeTasks = _showOnlyMyTasksInKanban ? myTasks : allTasks;

    return FadeSlideTransition(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ─── Scope Switcher & Kanban Status Header ──────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: isDark ? AppColors.cardDark : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
              ),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.2)
                      : Colors.black.withValues(alpha: 0.02),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                // Fluid Sliding Scope Switcher (macOS/iOS Segmented Control Style)
                SizedBox(
                  width: 380,
                  child: SlidingScopeSelector(
                    isOnlyMyTasks: _showOnlyMyTasksInKanban,
                    allTasksCount: allTasks.length,
                    myTasksCount: myTasks.length,
                    isDark: isDark,
                    onSelectionChanged: (val) {
                      setState(() {
                        _showOnlyMyTasksInKanban = val;
                        _overviewShowOnlyMyTasks = val;
                      });
                    },
                  ),
                ),
                const Spacer(),
                // Interaction hint
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.sparkles,
                      size: 13,
                      color: AppColors.primary.withValues(alpha: 0.8),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Drag your assigned cards across columns · Others\' cards are read-only',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? Colors.white54 : const Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ─── 5-Column Kanban Board with Smooth Transition ───────
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0.0, 0.025),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: KeyedSubtree(
              key: ValueKey<bool>(_showOnlyMyTasksInKanban),
              child: ProjectKanbanBoard(
                projectId: widget.projectId,
                tasks: activeTasks,
                isAdmin: false,
                isProjectManager: isProjectManager,
                allowAllTasksDrag: false,
                currentEmployeeName: employeeName,
                currentEmployeeId: employeeId,
                onAddTask: isProjectManager
                    ? () => _showAddProjectTaskDialog(
                        context,
                        isDark,
                        project,
                        employeeName,
                        employeeId,
                      )
                    : null,
                onEditTask: isProjectManager
                    ? (task) => _showEditProjectTaskDialog(
                        context,
                        isDark,
                        project,
                        employeeName,
                        employeeId,
                        task,
                      )
                    : null,
                onDeleteTask: isProjectManager
                    ? (taskId) async {
                        await ref.read(projectTasksProvider.notifier).deleteTask(taskId);
                        await ref.read(projectsProvider.notifier).deleteTask(widget.projectId, taskId);
                        if (mounted && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Task deleted successfully'),
                              behavior: SnackBarBehavior.floating,
                              duration: Duration(seconds: 2),
                            ),
                          );
                        }
                      }
                    : null,
                onTaskStatusChanged: (taskId, newStatus, {notes}) async {
                  if (newStatus == 'Review' && notes != null && notes.isNotEmpty) {
                    await ref
                        .read(projectTasksProvider.notifier)
                        .submitForReview(taskId, notes);
                  } else if (newStatus == 'Rework') {
                    await ref
                        .read(projectTasksProvider.notifier)
                        .sendToRework(taskId, notes ?? 'Rework requested by manager');
                  } else {
                    await ref
                        .read(projectTasksProvider.notifier)
                        .updateTaskStatus(taskId, newStatus);
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAddProjectTaskDialog(
    BuildContext context,
    bool isDark,
    ProjectModel project,
    String employeeName,
    String employeeId,
  ) {
    showAddProjectTaskDialog(
      context,
      isDark,
      project,
      employeeName,
      employeeId,
    );
  }

  void _showEditProjectTaskDialog(
    BuildContext context,
    bool isDark,
    ProjectModel project,
    String employeeName,
    String employeeId,
    ProjectTask task,
  ) {
    showEditProjectTaskDialog(
      context,
      isDark,
      project,
      employeeName,
      employeeId,
      task,
    );
  }

  // ─── TAB 3: Team Members Tab ────────────────────────────────
  Widget _buildTeamMembersTab(
    BuildContext context,
    bool isDark,
    ProjectModel project,
    String employeeName, [
    String employeeId = '',
  ]) {
    final allEmployees = ref.watch(employeesProvider);
    final displayMembers = <_DisplayMember>[];
    if (project.members.isNotEmpty) {
      for (final m in project.members) {
        final emp = allEmployees.where((e) {
          final eId = e.employeeId.trim().toLowerCase();
          final eId2 = e.id.trim().toLowerCase();
          final mId = m.employeeId.trim().toLowerCase();
          return (mId.isNotEmpty && (eId == mId || eId2 == mId)) ||
              (m.employeeName.trim().isNotEmpty &&
                  e.name.trim().toLowerCase() == m.employeeName.trim().toLowerCase());
        }).firstOrNull;
        final name = m.employeeName.trim().isNotEmpty
            ? m.employeeName.trim()
            : (emp?.name ?? (m.employeeId.isNotEmpty ? m.employeeId : 'Member'));
        displayMembers.add(_DisplayMember(
          employeeId: m.employeeId,
          name: name,
          role: m.role,
        ));
      }
    } else if (project.teamMembers.isNotEmpty) {
      for (final name in project.teamMembers) {
        displayMembers.add(_DisplayMember(
          employeeId: '',
          name: name,
          role: 'Member',
        ));
      }
    }

    // Derive effective manager: prefer project.manager field, else look for PM/Manager in team members
    final pmMember = project.manager.trim().isEmpty
        ? displayMembers.where((m) =>
            m.role.toLowerCase().contains('manager') ||
            m.role.toLowerCase() == 'project manager').firstOrNull
        : null;
    final effectiveManager = project.manager.trim().isNotEmpty
        ? project.manager.trim()
        : (pmMember?.name.trim().isNotEmpty == true ? pmMember!.name.trim() : '');
    final managerRoleLabel = pmMember?.role ?? (project.manager.trim().isNotEmpty ? 'Project Manager' : '');
    final managerName = effectiveManager.isNotEmpty ? effectiveManager : 'Unassigned';
    final managerDisplayWithRole = effectiveManager.isNotEmpty && managerRoleLabel.isNotEmpty
        ? '$effectiveManager ($managerRoleLabel)'
        : managerName;

    final canManageMembers = _canManageProject(project, employeeName, employeeId);

    return FadeSlideTransition(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Project Manager Spotlight Card
          _buildProjectManagerCard(isDark, managerDisplayWithRole),
          const SizedBox(height: 14),

          // 2. Assigned Team Members Card
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: isDark ? AppColors.cardDark : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFFE2E8F0),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header Row
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.users,
                              size: 16, color: AppColors.primary),
                          const SizedBox(width: 8),
                          Text(
                            'Assigned Team Members (${displayMembers.length})',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                      if (canManageMembers)
                        OutlinedButton.icon(
                          onPressed: _isLoadingDetails
                              ? null
                              : () => _showAddMemberDialog(context, isDark, project),
                          icon: const Icon(LucideIcons.plus, size: 14),
                          label: const Text(
                            'Add Member',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: isDark
                                ? AppColors.primaryLight
                                : AppColors.primary,
                            backgroundColor: isDark
                                ? Colors.white.withValues(alpha: 0.04)
                                : Colors.white,
                            side: BorderSide(
                              color: isDark
                                  ? AppColors.primaryLight
                                      .withValues(alpha: 0.4)
                                  : AppColors.primary.withValues(alpha: 0.45),
                              width: 1.0,
                            ),
                            minimumSize: const Size(0, 32),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 0),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : const Color(0xFFF1F5F9),
                ),

                // Members List or Empty State
                if (_isLoadingDetails && displayMembers.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    alignment: Alignment.center,
                    child: const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else if (displayMembers.isEmpty)
                  _buildEmptyMembersState(
                      context, isDark, project, canManageMembers)
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: displayMembers.length,
                    separatorBuilder: (_, __) => Divider(
                      height: 1,
                      thickness: 1,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : const Color(0xFFF1F5F9),
                    ),
                    itemBuilder: (ctx, index) {
                      final m = displayMembers[index];
                      final emp = allEmployees.where((e) {
                        if (m.employeeId.isNotEmpty) {
                          return e.employeeId == m.employeeId ||
                              e.id == m.employeeId;
                        }
                        return e.name.toLowerCase().trim() ==
                            m.name.toLowerCase().trim();
                      }).firstOrNull;
                      return _buildMemberRow(
                        context,
                        isDark,
                        project,
                        m,
                        emp,
                        canManageMembers,
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProjectManagerCard(bool isDark, String managerName) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? AppColors.primary.withValues(alpha: 0.25)
              : AppColors.primary.withValues(alpha: 0.18),
          width: 1.0,
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.primary.withValues(alpha: 0.15),
            child: Text(
              managerName.isNotEmpty ? managerName[0].toUpperCase() : 'M',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  managerName,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color:
                        isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'Project Manager',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatMemberSubtitle(String role, EmployeeModel? emp) {
    if (role.contains('·')) return role;
    final designation = emp?.designation.trim() ?? '';
    if (designation.isNotEmpty) {
      if (role.toLowerCase() == 'member' || role.isEmpty) {
        return designation;
      }
      if (designation.toLowerCase() != role.toLowerCase()) {
        return '$role · $designation';
      }
    }
    return role.isNotEmpty ? role : 'Team Member';
  }

  Widget _buildMemberAvatar(String name, bool isDark) {
    final initial = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'M';
    const palettes = [
      (Color(0xFFEDE9FE), Color(0xFF7C3AED)), // purple
      (Color(0xFFDCFCE7), Color(0xFF16A34A)), // green
      (Color(0xFFDBEAFE), Color(0xFF2563EB)), // blue
      (Color(0xFFFEF3C7), Color(0xFFD97706)), // amber
      (Color(0xFFFCE7F3), Color(0xFFDB2777)), // pink
      (Color(0xFFE0E7FF), Color(0xFF4F46E5)), // indigo
    ];
    final hash = name.codeUnits.fold(0, (prev, elem) => prev + elem);
    final (bg, fg) = palettes[hash % palettes.length];

    return CircleAvatar(
      radius: 17,
      backgroundColor: isDark ? AppColors.primary.withValues(alpha: 0.25) : bg,
      child: Text(
        initial,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: isDark ? AppColors.primaryLight : fg,
        ),
      ),
    );
  }

  Widget _buildMemberRow(
    BuildContext context,
    bool isDark,
    ProjectModel project,
    _DisplayMember member,
    EmployeeModel? employee,
    bool canManageMembers,
  ) {
    final subtitle = _formatMemberSubtitle(member.role, employee);
    final canRemove = canManageMembers && member.employeeId.isNotEmpty;

    final menuItems = <ApexMenuItem<String>>[
      const ApexMenuItem(
        value: 'profile',
        label: 'View Profile',
        icon: LucideIcons.user,
      ),
      if (canRemove)
        const ApexMenuItem(
          value: 'remove',
          label: 'Remove from Project',
          icon: LucideIcons.userMinus,
          isDestructive: true,
        ),
    ];

    return InkWell(
      onTap: () => _viewMemberProfile(context, employee, member.name),
      hoverColor: isDark
          ? Colors.white.withValues(alpha: 0.03)
          : const Color(0xFFF8FAFC),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            _buildMemberAvatar(member.name, isDark),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    member.name,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            ApexActionMenu<String>(
              items: menuItems,
              onSelected: (val) {
                if (val == 'profile') {
                  _viewMemberProfile(context, employee, member.name);
                } else if (val == 'remove') {
                  _confirmRemoveMember(context, isDark, project, member);
                }
              },
              child: Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  LucideIcons.ellipsisVertical,
                  size: 16,
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyMembersState(
    BuildContext context,
    bool isDark,
    ProjectModel project,
    bool canManageMembers,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
              ),
              child: Icon(
                LucideIcons.users,
                size: 28,
                color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'No team members yet',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Add employees to this project',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white54 : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _viewMemberProfile(
      BuildContext context, EmployeeModel? emp, String memberName) async {
    UserModel? fullUser;
    final uid = emp?.id ?? '';
    if (uid.isNotEmpty) {
      try {
        final authService = ref.read(authServiceProvider);
        fullUser = await authService.getUserDetails(uid);
      } catch (_) {}
    }

    if (!context.mounted) return;

    final String resolvedEmpId = (emp?.employeeId != null && emp!.employeeId.trim().isNotEmpty)
        ? emp.employeeId.trim()
        : (uid.toUpperCase().startsWith('EMP')
            ? uid
            : 'EMP-');

    final fallbackUser = UserModel(
      uid: uid,
      employeeId: resolvedEmpId,
      name: emp?.name ?? memberName,
      email: emp?.email ?? '',
      phone: emp?.phone ?? '',
      role: emp?.role ?? 'Employee',
      department: emp?.department ?? '',
      designation: emp?.designation ?? '',
      joiningDate: emp?.joinDate.toIso8601String() ?? '',
      dob: emp?.dob,
      about: emp?.about,
      profileImageUrl: emp?.profileImageUrl,
      skills: emp?.skills ?? const [],
      socialLinkedin: emp?.socialLinkedin,
      socialGithub: emp?.socialGithub,
      socialInstagram: emp?.socialInstagram,
    );

    final modalUser = (fullUser != null &&
            fullUser.employeeId != null &&
            fullUser.employeeId!.trim().isNotEmpty &&
            fullUser.employeeId!.trim() != '—')
        ? fullUser
        : (fullUser != null
            ? UserModel(
                uid: fullUser.uid,
                employeeId: resolvedEmpId,
                name: fullUser.name,
                email: fullUser.email,
                phone: fullUser.phone,
                role: fullUser.role,
                department: fullUser.department,
                designation: fullUser.designation,
                joiningDate: fullUser.joiningDate,
                dob: fullUser.dob,
                about: fullUser.about,
                education: fullUser.education,
                experience: fullUser.experience,
                profileImageUrl: fullUser.profileImageUrl,
                skills: fullUser.skills,
                socialLinkedin: fullUser.socialLinkedin,
                socialGithub: fullUser.socialGithub,
                socialInstagram: fullUser.socialInstagram,
                status: fullUser.status,
              )
            : fallbackUser);

    showWorkspaceDialog(
      context: context,
      builder: (_) => EmployeeProfileModal(user: modalUser),
    );
  }

  Future<void> _confirmRemoveMember(
    BuildContext context,
    bool isDark,
    ProjectModel project,
    _DisplayMember member,
  ) async {
    final confirm = await showWorkspaceDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFE2E8F0),
          ),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(LucideIcons.userMinus,
                  size: 20, color: AppColors.error),
            ),
            const SizedBox(width: 12),
            const Text(
              'Remove Member',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        content: Text(
          'Are you sure you want to remove "${member.name}" from ${project.projectName}?',
          style: TextStyle(
            fontSize: 13,
            color: isDark ? Colors.white70 : const Color(0xFF475569),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: isDark ? Colors.white60 : const Color(0xFF64748B),
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirm == true && context.mounted) {
      try {
        await ref
            .read(projectsProvider.notifier)
            .removeMember(project.id, member.employeeId);
        await _loadDetails();
        if (context.mounted) {
          ToastService.show(
            context,
            message: '${member.name} removed from project',
            type: ToastType.info,
          );
        }
      } catch (e) {
        if (context.mounted) {
          final raw = e.toString();
          final msg = raw.startsWith('Exception: ')
              ? raw.substring('Exception: '.length)
              : raw;
          ToastService.show(
            context,
            message: msg,
            type: ToastType.error,
          );
        }
      }
    }
  }

  void _showAddMemberDialog(
    BuildContext context,
    bool isDark,
    ProjectModel project,
  ) {
    final allEmployees = ref.read(employeesProvider);
    final existingMemberIds = <String>{
      for (final m in project.members) ...[
        if (m.employeeId.trim().isNotEmpty) m.employeeId.trim().toLowerCase(),
        if (m.id > 0) m.id.toString().toLowerCase().trim(),
      ],
    };
    final existingNames = <String>{
      for (final m in project.members)
        if (m.employeeName.trim().isNotEmpty) m.employeeName.trim().toLowerCase(),
      for (final n in project.teamMembers)
        if (n.trim().isNotEmpty) n.trim().toLowerCase(),
    };

    final availableEmployees = allEmployees.where((e) {
      final empId1 = e.employeeId.trim().toLowerCase();
      final empId2 = e.id.trim().toLowerCase();
      final empName = e.name.trim().toLowerCase();

      final isIdMatch = (empId1.isNotEmpty && existingMemberIds.contains(empId1)) ||
                        (empId2.isNotEmpty && existingMemberIds.contains(empId2));
      final isNameMatch = empName.isNotEmpty && existingNames.contains(empName);

      return !isIdMatch && !isNameMatch;
    }).toList();

    final selectedEmployees = <String, EmployeeModel>{};
    final searchController = TextEditingController();
    bool isAdding = false;

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final query = searchController.text.trim().toLowerCase();
          final filtered = availableEmployees.where((e) {
            if (query.isEmpty) return true;
            return e.name.toLowerCase().contains(query) ||
                e.designation.toLowerCase().contains(query) ||
                e.department.toLowerCase().contains(query);
          }).toList();

          return AlertDialog(
            backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            actionsPadding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(LucideIcons.userPlus,
                      size: 18, color: AppColors.primary),
                ),
                const SizedBox(width: 10),
                Text(
                  'Add Team Members',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Search Field
                  TextField(
                    controller: searchController,
                    onChanged: (_) => setS(() {}),
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search employees...',
                      hintStyle: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                      ),
                      prefixIcon: Icon(
                        LucideIcons.search,
                        size: 16,
                        color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                      ),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      filled: true,
                      fillColor: isDark
                          ? Colors.white.withValues(alpha: 0.04)
                          : const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: isDark
                              ? Colors.white12
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: isDark
                              ? Colors.white12
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                          color: AppColors.primary,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Employee Multi-Select List
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 260),
                    child: filtered.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: Text(
                                availableEmployees.isEmpty
                                    ? 'All employees are already added to this project.'
                                    : 'No employees found matching "$query"',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: isDark
                                      ? Colors.white54
                                      : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) => Divider(
                              height: 1,
                              thickness: 1,
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.05)
                                  : const Color(0xFFF1F5F9),
                            ),
                            itemBuilder: (ctx, index) {
                              final emp = filtered[index];
                              final empKey = emp.employeeId.isNotEmpty
                                  ? emp.employeeId
                                  : emp.id;
                              final isSelected =
                                  selectedEmployees.containsKey(empKey);

                              // Format minimal role: e.g. "Developer · Frontend" or "Designer · UI/UX" or "Tester"
                              String subtitle;
                              final des = emp.designation.trim();
                              final dept = emp.department.trim();
                              if (des.isNotEmpty &&
                                  dept.isNotEmpty &&
                                  dept.toLowerCase() != 'general' &&
                                  !des
                                      .toLowerCase()
                                      .contains(dept.toLowerCase())) {
                                subtitle = '$des · $dept';
                              } else if (des.isNotEmpty) {
                                subtitle = des;
                              } else if (dept.isNotEmpty &&
                                  dept.toLowerCase() != 'general') {
                                subtitle = dept;
                              } else {
                                subtitle = 'Team Member';
                              }

                              return InkWell(
                                onTap: () {
                                  setS(() {
                                    if (isSelected) {
                                      selectedEmployees.remove(empKey);
                                    } else {
                                      selectedEmployees[empKey] = emp;
                                    }
                                  });
                                },
                                borderRadius: BorderRadius.circular(8),
                                hoverColor: isDark
                                    ? Colors.white.withValues(alpha: 0.04)
                                    : const Color(0xFFF8FAFC),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 8),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: Checkbox(
                                          value: isSelected,
                                          activeColor: AppColors.primary,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          side: BorderSide(
                                            color: isDark
                                                ? Colors.white38
                                                : const Color(0xFFCBD5E1),
                                            width: 1.5,
                                          ),
                                          onChanged: (val) {
                                            setS(() {
                                              if (val == true) {
                                                selectedEmployees[empKey] = emp;
                                              } else {
                                                selectedEmployees
                                                    .remove(empKey);
                                              }
                                            });
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              emp.name,
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: isDark
                                                    ? Colors.white
                                                    : const Color(0xFF0F172A),
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              subtitle,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: isDark
                                                    ? Colors.white54
                                                    : const Color(0xFF64748B),
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isAdding ? null : () => Navigator.pop(ctx),
                child: Text(
                  'Cancel',
                  style: TextStyle(
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  ),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDark
                      ? const Color(0xFF0F172A)
                      : const Color(0xFFF1F5F9),
                  foregroundColor:
                      isDark ? AppColors.primaryLight : AppColors.primary,
                  side: BorderSide(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFE2E8F0),
                  ),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 18, vertical: 9),
                ),
                onPressed: (selectedEmployees.isEmpty || isAdding)
                    ? null
                    : () async {
                        setS(() => isAdding = true);
                        try {
                          final count = selectedEmployees.length;
                          for (final emp in selectedEmployees.values) {
                            final empId = emp.employeeId.isNotEmpty
                                ? emp.employeeId
                                : emp.id;
                            final role = emp.designation.isNotEmpty
                                ? emp.designation
                                : 'Member';
                            await ref
                                .read(projectsProvider.notifier)
                                .addMember(
                                  project.id,
                                  empId,
                                  emp.name,
                                  role: role,
                                );
                          }
                          await _loadDetails();
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            ToastService.show(
                              context,
                              message: count == 1
                                  ? 'Added 1 member to project'
                                  : 'Added $count members to project',
                              type: ToastType.success,
                            );
                          }
                        } catch (e) {
                          setS(() => isAdding = false);
                          if (context.mounted) {
                            final raw = e.toString();
                            final msg = raw.startsWith('Exception: ')
                                ? raw.substring('Exception: '.length)
                                : raw;
                            ToastService.show(
                              context,
                              message: msg,
                              type: ToastType.error,
                            );
                          }
                        }
                      },
                child: isAdding
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                              isDark ? AppColors.primaryLight : AppColors.primary),
                        ),
                      )
                    : Text(
                        selectedEmployees.isEmpty
                            ? 'Add Members'
                            : 'Add Members (${selectedEmployees.length})',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isDark ? AppColors.primaryLight : AppColors.primary,
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ─── TAB 4: Documents Tab (Embedded Workspace) ──────────────
  Widget _buildDocumentsTab(
    BuildContext context,
    bool isDark,
    ProjectModel project,
  ) {
    return FadeSlideTransition(
      child: ProjectDocumentsScreen(
        projectId: project.id,
        projectName: project.projectName,
        isEmbedded: true,
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Running':
      case 'In Progress':
        return AppColors.info;
      case 'Done':
      case 'Approved':
      case 'Completed':
        return AppColors.success;
      case 'Ready for Review':
      case 'Review':
        return AppColors.primary;
      case 'Rejected':
        return AppColors.error;
      case 'OnHold':
      case 'Pending':
        return AppColors.warning;
      default:
        return Colors.grey;
    }
  }
}

class _DisplayMember {
  final String employeeId;
  final String name;
  final String role;
  const _DisplayMember({
    required this.employeeId,
    required this.name,
    required this.role,
  });
}
