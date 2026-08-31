import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';
import '../../models/project_task_model.dart';
import '../../models/project_model.dart';
import '../../providers/projects_provider.dart';
import '../../providers/project_task_provider.dart';
import '../../widgets/project/project_chat_drawer.dart';
import '../../providers/profile_provider.dart';
import '../../animations/fade_slide_transition.dart';
import '../shared/project_documents_screen.dart';
import '../../utils/workspace_utils.dart';
import '../../widgets/project/project_kanban_board.dart';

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

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();  
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final userProfile = ref.watch(profileProvider);
    final employeeName = userProfile.name.isNotEmpty
        ? userProfile.name
        : 'vishu';

    final projects = ref.watch(employeeProjectsProvider);
    final project = projects.where((p) => p.id == widget.projectId).firstOrNull;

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
                onPressed: () => context.pop(),
                icon: const Icon(LucideIcons.arrowLeft, size: 16),
                label: const Text('Back to Projects'),
              ),
            ],
          ),
        ),
      );
    }

    final myTasks = ref.watch(
      tasksForEmployeeInProjectProvider((
        projectId: widget.projectId,
        employeeName: employeeName,
      )),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header (Back + Title + Actions) ──
              _buildHeader(context, isDark, project),
              const SizedBox(height: 20),

              // ── Compact Summary Bar (4 Balanced Cards) ──
              _buildSummaryBar(isDark, project, myTasks.length),
              const SizedBox(height: 12),

              // ── Navigation Tabs ──
              _buildTabBar(isDark, myTasks.length),
              const SizedBox(height: 12),

              // ── Tab Views ──
              AnimatedBuilder(
                animation: _tabController,
                builder: (context, _) {
                  if (_tabController.index == 0) {
                    return _buildOverviewTab(context, isDark, project);
                  } else {
                    return _buildMyTasksTab(context, isDark, myTasks, employeeName);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Header Widget ──────────────────────────────────────────
  Widget _buildHeader(BuildContext context, bool isDark, ProjectModel project) {
    return Row(
      children: [
        InkWell(
          onTap: () => context.pop(),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white10
                  : Colors.black.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              LucideIcons.arrowLeft,
              size: 20,
              color: isDark ? Colors.white : AppColors.textPrimaryLight,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                project.projectName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${project.clientName} · ${project.companyName}',
                style: TextStyle(
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                ),
              ),
            ],
          ),
        ),
        // Project Chat button
        TextButton.icon(
          onPressed: () => showProjectChatDrawer(context, project),
          icon: const Icon(LucideIcons.messageSquare, size: 15),
          label: const Text(
            'Project Chat',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.primary,
            backgroundColor: AppColors.primary.withValues(alpha: 0.08),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            shape: const StadiumBorder(),
          ),
        ),
        const SizedBox(width: 10),
        // Documents button
        OutlinedButton.icon(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ProjectDocumentsScreen(
                projectId: project.id,
                projectName: project.projectName,
              ),
            ),
          ),
          icon: const Icon(LucideIcons.fileText, size: 15),
          label: const Text(
            'Documents',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            shape: const StadiumBorder(),
          ),
        ),
      ],
    );
  }

  // ─── Summary Bar (4 Balanced Cards) ─────────────────────────
  Widget _buildSummaryBar(bool isDark, ProjectModel project, int myTaskCount) {
    final statusColor = _statusColor(project.status);
    final progress = project.calculatedProgress;

    return Row(
      children: [
        _statCard(
          label: 'Status',
          value: project.status,
          color: statusColor,
          icon: LucideIcons.activity,
          isDark: isDark,
        ),
        const SizedBox(width: 12),
        _statCard(
          label: 'Deadline',
          value: DateFormat('d MMM yyyy').format(project.deadline),
          color: AppColors.warning,
          icon: LucideIcons.calendar,
          isDark: isDark,
        ),
        const SizedBox(width: 12),
        _statCard(
          label: 'Overall Progress',
          value: '${progress.toStringAsFixed(0)}%',
          color: AppColors.success,
          icon: LucideIcons.trendingUp,
          isDark: isDark,
          subWidget: Container(
            margin: const EdgeInsets.only(top: 4),
            height: 4,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.grey.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(4),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: (progress / 100).clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.success,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        _statCard(
          label: 'My Tasks',
          value: '$myTaskCount',
          color: AppColors.info,
          icon: LucideIcons.listChecks,
          isDark: isDark,
        ),
      ],
    );
  }

  Widget _statCard({
    required String label,
    required String value,
    required Color color,
    required IconData icon,
    required bool isDark,
    Widget? subWidget,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? AppColors.cardDark : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
          ),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: color, size: 14),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.bold,
                color: color,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (subWidget != null) subWidget,
          ],
        ),
      ),
    );
  }

  // ─── Tab Bar Widget ─────────────────────────────────────────
  Widget _buildTabBar(bool isDark, int myTaskCount) {
    return Align(
      alignment: Alignment.centerLeft,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 24),
            padding: const EdgeInsets.all(4),
            constraints: BoxConstraints(
              minWidth: (constraints.maxWidth - 48).clamp(0.0, double.infinity),
            ),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white,
              borderRadius: BorderRadius.circular(30),
              border: isDark ? null : Border.all(color: Colors.grey.shade200),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.max,
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _AnimatedTabButton(
                  title: 'Overview',
                  icon: LucideIcons.layoutDashboard,
                  isActive: _tabController.index == 0,
                  onTap: () => setState(() => _tabController.index = 0),
                ),
                _AnimatedTabButton(
                  title: 'My Tasks ($myTaskCount)',
                  icon: LucideIcons.checkSquare,
                  isActive: _tabController.index == 1,
                  onTap: () => setState(() => _tabController.index = 1),
                ),
                _AnimatedTabButton(
                  title: 'Team Members',
                  icon: LucideIcons.users,
                  isActive: _tabController.index == 2,
                  onTap: () => setState(() => _tabController.index = 2),
                ),
              ],
            ),
          );
        }
      ),
    );
  }

  // ─── TAB 1: Overview Tab ────────────────────────────────────
  Widget _buildOverviewTab(BuildContext context, bool isDark, ProjectModel project) {
    final membersList = project.members.isNotEmpty
        ? project.members.map((m) => {'name': m.employeeName, 'role': m.role}).toList()
        : project.teamMembers.map((name) => {'name': name, 'role': 'Member'}).toList();

    return FadeSlideTransition(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Project Description Card
          Container(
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
                    const Icon(LucideIcons.fileText, size: 18, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Text(
                      'Project Description & Goals',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : AppColors.textPrimaryLight,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  project.description.isNotEmpty
                      ? project.description
                      : 'No detailed description provided for this project.',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Project Team Members Card
          Container(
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
                              const Icon(LucideIcons.users, size: 18, color: AppColors.primary),
                              const SizedBox(width: 8),
                              Text(
                                'Project Team (${membersList.length})',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (membersList.isEmpty)
                        Text(
                          'No team members registered yet.',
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
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
                                    backgroundColor: AppColors.primary.withValues(alpha: 0.2),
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
                ),
        ],
      ),
    );
  }

  // ─── TAB 2: My Tasks Tab ────────────────────────────────────
  Widget _buildMyTasksTab(BuildContext context, bool isDark, List<ProjectTask> myTasks, String employeeName) {
    return FadeSlideTransition(
      child: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: ProjectKanbanBoard(
          projectId: widget.projectId,
          tasks: myTasks,
          isAdmin: false,
          currentEmployeeName: employeeName,
          onTaskStatusChanged: (taskId, newStatus, {notes}) async {
            if (newStatus == 'Review' && notes != null && notes.isNotEmpty) {
              await ref.read(projectTasksProvider.notifier).submitForReview(taskId, notes);
            } else {
              await ref.read(projectTasksProvider.notifier).updateTaskStatus(taskId, newStatus);
            }
          },
        ),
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

  Color _priorityColor(String priority) {
    switch (priority) {
      case 'High':
        return AppColors.error;
      case 'Medium':
        return AppColors.warning;
      default:
        return AppColors.info;
    }
  }
}

class _AnimatedTabButton extends StatefulWidget {
  final String title;
  final IconData? icon;
  final bool isActive;
  final VoidCallback onTap;
  
  const _AnimatedTabButton({required this.title, this.icon, required this.isActive, required this.onTap});

  @override
  State<_AnimatedTabButton> createState() => _AnimatedTabButtonState();
}

class _AnimatedTabButtonState extends State<_AnimatedTabButton> {
  bool _isHovered = false;
  
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = widget.isActive ? AppColors.primary : (isDark ? Colors.grey.shade400 : Colors.grey.shade600);
    final bgColor = _isHovered 
      ? AppColors.primary.withValues(alpha: 0.1) 
      : Colors.transparent;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          decoration: BoxDecoration(
            color: widget.isActive ? AppColors.primary.withValues(alpha: 0.05) : bgColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: widget.isActive || _isHovered 
                  ? AppColors.primary.withValues(alpha: 0.2) 
                  : Colors.transparent,
              width: 1,
            ),
          ),
          child: Stack(
            alignment: Alignment.bottomCenter,
            clipBehavior: Clip.none,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.icon != null) ...[
                      Icon(widget.icon, size: 15, color: color),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      widget.title,
                      style: TextStyle(
                        color: color,
                        fontWeight: widget.isActive ? FontWeight.bold : FontWeight.w500,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: TweenAnimationBuilder<double>(
                  duration: const Duration(milliseconds: 200),
                  tween: Tween<double>(begin: 0.0, end: (widget.isActive || _isHovered) ? 1.0 : 0.0),
                  builder: (context, value, child) {
                    return Align(
                      alignment: Alignment.center,
                      child: FractionallySizedBox(
                        widthFactor: value,
                        child: Container(
                          height: 3,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
