import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';
import '../../models/project_model.dart';
import '../../models/project_task_model.dart';
import '../../providers/projects_provider.dart';
import '../../providers/employees_provider.dart';
import '../../providers/inquiry_provider.dart';
import '../../providers/settings_provider.dart';
import '../../utils/pdf_generator.dart';

import '../../utils/workspace_utils.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';
import '../../widgets/project/project_chat_drawer.dart';

// ─── Gradient for Project Avatar ─────────────────────────────
const _projectGradients = [
  [Color(0xFF6366F1), Color(0xFF8B5CF6)],
  [Color(0xFF3B82F6), Color(0xFF06B6D4)],
  [Color(0xFF10B981), Color(0xFF34D399)],
  [Color(0xFFF59E0B), Color(0xFFF97316)],
  [Color(0xFFEC4899), Color(0xFFF43F5E)],
  [Color(0xFF8B5CF6), Color(0xFFD946EF)],
  [Color(0xFF14B8A6), Color(0xFF0EA5E9)],
  [Color(0xFF64748B), Color(0xFF475569)],
];

List<Color> _gradientForProject(String name) {
  final hash = name.codeUnits.fold(0, (a, b) => a + b);
  return _projectGradients[hash % _projectGradients.length];
}

Color _statusColor(String status, bool isOverdue) {
  if (isOverdue) return AppColors.error;
  switch (status.toLowerCase()) {
    case 'done':
    case 'completed':
      return AppColors.success;
    case 'running':
    case 'in progress':
      return const Color(0xFF3B82F6);
    case 'review':
      return const Color(0xFF8B5CF6);
    case 'pending':
    default:
      return AppColors.warning;
  }
}

Color _priorityColor(String priority) {
  switch (priority.toLowerCase()) {
    case 'urgent':
      return const Color(0xFFEF4444);
    case 'high':
      return const Color(0xFFF97316);
    case 'medium':
      return const Color(0xFF3B82F6);
    case 'low':
    default:
      return const Color(0xFF10B981);
  }
}

class AdminProjectDetailScreen extends ConsumerStatefulWidget {
  final String projectId;
  const AdminProjectDetailScreen({super.key, required this.projectId});

  @override
  ConsumerState<AdminProjectDetailScreen> createState() =>
      _AdminProjectDetailScreenState();
}

class _AdminProjectDetailScreenState
    extends ConsumerState<AdminProjectDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDetails();
    });
  }

  Future<void> _loadDetails() async {
    setState(() => _isLoading = true);
    try {
      await ref.read(projectsProvider.notifier).loadProjectDetail(widget.projectId);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final projects = ref.watch(projectsProvider);
    final employees = ref.watch(employeesProvider);
    final project = projects.where((p) => p.id == widget.projectId).firstOrNull;

    if (project == null && !_isLoading) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.folderX, size: 48, color: Colors.grey),
              const SizedBox(height: 12),
              const Text('Project not found', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () => context.pop(),
                icon: const Icon(LucideIcons.arrowLeft, size: 16),
                label: const Text('Go Back'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (project == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final colors = _gradientForProject(project.projectName);
    final statusClr = _statusColor(project.status, project.isOverdue);
    final priorityClr = _priorityColor(project.priority);
    final currencyFmt = NumberFormat.currency(symbol: '₹', decimalDigits: 0, locale: 'en_IN');
    final dateFmt = DateFormat('dd MMM yyyy');

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      body: CustomScrollView(
        slivers: [
          // ── App Bar & Header ──────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Back Button & Breadcrumbs
                  Row(
                    children: [
                      InkWell(
                        onTap: () => context.pop(),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1E293B) : Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LucideIcons.arrowLeft, size: 14),
                              SizedBox(width: 6),
                              Text('Projects', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Text('/', style: TextStyle(color: Colors.grey)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          project.projectName,
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Project Header Card
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E293B) : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Project Avatar
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(colors: colors),
                                boxShadow: [
                                  BoxShadow(
                                    color: colors.first.withValues(alpha: 0.35),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                project.projectName.isNotEmpty ? project.projectName[0].toUpperCase() : 'P',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 22,
                                ),
                              ),
                            ),
                            const SizedBox(width: 18),

                            // Project Name, Company, Badges
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          project.projectName,
                                          style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${project.companyName.isNotEmpty ? project.companyName : project.clientName} · Client: ${project.clientName}',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      // Status Badge
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: statusClr.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: statusClr.withValues(alpha: 0.3)),
                                        ),
                                        child: Text(
                                          project.isOverdue ? 'Overdue' : project.status,
                                          style: TextStyle(color: statusClr, fontWeight: FontWeight.bold, fontSize: 11.5),
                                        ),
                                      ),
                                      // Priority Badge
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: priorityClr.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: priorityClr.withValues(alpha: 0.3)),
                                        ),
                                        child: Text(
                                          'Priority: ${project.priority}',
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11.5),
                                        ),
                                      ),
                                      if (project.leadId != null && project.leadId!.isNotEmpty)
                                        InkWell(
                                          onTap: () => context.go('/admin/leads?targetId=${project.leadId}'),
                                          borderRadius: BorderRadius.circular(12),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: AppColors.primary.withValues(alpha: 0.12),
                                              borderRadius: BorderRadius.circular(12),
                                              border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(LucideIcons.link, size: 12, color: AppColors.primary),
                                                const SizedBox(width: 4),
                                                Text(
                                                  'Source Lead: LD-${int.tryParse(project.leadId!) != null ? int.parse(project.leadId!).toString().padLeft(4, '0') : project.leadId}',
                                                  style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 11.5),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      if (project.isArchived)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: Colors.grey.withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: const Text('Archived', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold, fontSize: 11.5)),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            // Edit & Action Buttons
                            Row(
                              children: [
                                ElevatedButton.icon(
                                  onPressed: () => showProjectChatDrawer(context, project),
                                  icon: const Icon(LucideIcons.messageSquare, size: 15),
                                  label: const Text('Project Chat'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    elevation: 0,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: () => _showEditDialog(context, isDark, project, employees),
                                  icon: const Icon(LucideIcons.edit2, size: 15),
                                  label: const Text('Edit Project'),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                PopupMenuButton<String>(
                                  icon: const Icon(LucideIcons.moreVertical, size: 18),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                                  onSelected: (val) {
                                    if (val == 'archive') {
                                      _toggleArchive(project);
                                    } else if (val == 'delete') {
                                      _confirmDelete(context, project);
                                    }
                                  },
                                  itemBuilder: (ctx) => [
                                    PopupMenuItem(
                                      value: 'archive',
                                      child: Row(
                                        children: [
                                          Icon(project.isArchived ? LucideIcons.archiveRestore : LucideIcons.archive, size: 16),
                                          const SizedBox(width: 10),
                                          Text(project.isArchived ? 'Unarchive Project' : 'Archive Project'),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'delete',
                                      child: Row(
                                        children: [
                                          Icon(LucideIcons.trash2, size: 16, color: AppColors.error),
                                          SizedBox(width: 10),
                                          Text('Delete Project', style: TextStyle(color: AppColors.error)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),

                        const SizedBox(height: 20),
                        const Divider(height: 1),
                        const SizedBox(height: 16),

                        // Metric Row
                        Row(
                          children: [
                            _headerStat('Manager', project.manager.isNotEmpty ? project.manager : 'Unassigned', LucideIcons.userCheck, isDark),
                            _headerStat('Budget', currencyFmt.format(project.budget), LucideIcons.indianRupee, isDark),
                            _headerStat('Deadline', dateFmt.format(project.deadline), LucideIcons.calendar, isDark, subtitle: project.deadlineLabel, isAlert: project.isOverdue),
                            _headerStat('Tasks', '${project.completedTasks}/${project.totalTasks} Done', LucideIcons.checkSquare, isDark),
                            _headerStat('Team Members', '${project.memberCount} Members', LucideIcons.users, isDark),
                          ],
                        ),

                        const SizedBox(height: 18),

                        // Authoritative Progress Bar
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Overall Progress (Calculated from tasks)',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                  ),
                                ),
                                Text(
                                  '${project.progress.toStringAsFixed(0)}%',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: project.progress >= 100 ? AppColors.success : AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: project.progressFraction,
                                minHeight: 8,
                                backgroundColor: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  project.progress >= 100 ? AppColors.success : AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Tab Bar
                  Container(
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E293B) : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                    ),
                    child: TabBar(
                      controller: _tabController,
                      labelColor: Colors.white,
                      unselectedLabelColor: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                      indicator: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      indicatorSize: TabBarIndicatorSize.tab,
                      dividerColor: Colors.transparent,
                      tabs: [
                        const Tab(text: 'Overview'),
                        Tab(text: 'Tasks (${project.tasks.length})'),
                        Tab(text: 'Team Members (${project.members.length})'),
                        Tab(text: 'Activity History (${project.activityLogs.length})'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Tab Views ────────────────────────────────────────────────
          SliverFillRemaining(
            hasScrollBody: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildOverviewTab(project, isDark),
                  _buildTasksTab(project, isDark, employees),
                  _buildMembersTab(project, isDark, employees),
                  _buildActivityTab(project, isDark),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── 1. Overview Tab ──────────────────────────────────────────
  Widget _buildOverviewTab(ProjectModel project, bool isDark) {
    final leads = ref.watch(leadsProvider).leads;
    final sourceLead = project.leadId != null
        ? leads.where((l) => l.id == project.leadId).firstOrNull
        : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (project.leadId != null && project.leadId!.isNotEmpty) ...[
            _cardContainer(
              isDark: isDark,
              title: 'Source Lead & Requirement Traceability',
              icon: LucideIcons.link,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          'Source Lead: LD-${project.leadId!.padLeft(5, '0')}',
                          style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary, fontSize: 13),
                        ),
                      ),
                      if (sourceLead != null) ...[
                        const SizedBox(width: 10),
                        Text(
                          '· Client: ${sourceLead.clientName}',
                          style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text('Documents', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.fileText, color: AppColors.primary, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Requirement Document', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              const SizedBox(height: 2),
                              Text('Generated from Lead: LD-${project.leadId!.padLeft(5, '0')}', style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600)),
                            ],
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: sourceLead == null
                              ? null
                              : () async {
                                  final messenger = ScaffoldMessenger.of(context);
                                  messenger.showSnackBar(
                                    const SnackBar(
                                      content: Text('Generating PDF...'),
                                      duration: Duration(seconds: 1),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                  try {
                                    await ref.read(companySettingsProvider.notifier).loadSettings();
                                    final settings = ref.read(companySettingsProvider);
                                    final path = await PdfGenerator.generateLeadPdf(sourceLead, settings);
                                    messenger.hideCurrentSnackBar();
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text('PDF generated successfully: $path'),
                                        backgroundColor: AppColors.success,
                                        behavior: SnackBarBehavior.floating,
                                        duration: const Duration(seconds: 4),
                                      ),
                                    );
                                  } catch (e) {
                                    messenger.hideCurrentSnackBar();
                                    messenger.showSnackBar(
                                      SnackBar(content: Text('Error generating PDF: $e'), backgroundColor: AppColors.error, behavior: SnackBarBehavior.floating),
                                    );
                                  }
                                },
                          icon: const Icon(LucideIcons.download, size: 14),
                          label: const Text('Download PDF'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          _cardContainer(
            isDark: isDark,
            title: 'Project Description',
            icon: LucideIcons.fileText,
            child: Text(
              project.description.isNotEmpty
                  ? project.description
                  : 'No detailed description provided for this project.',
              style: TextStyle(
                fontSize: 14,
                height: 1.6,
                color: isDark ? Colors.grey.shade300 : Colors.grey.shade800,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _cardContainer(
                  isDark: isDark,
                  title: 'Client Information',
                  icon: LucideIcons.user,
                  child: Column(
                    children: [
                      _infoRow('Client Name', project.clientName, isDark),
                      _infoRow('Company', project.companyName, isDark),
                      _infoRow('Assigned Manager', project.manager, isDark),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _cardContainer(
                  isDark: isDark,
                  title: 'Timeline & Dates',
                  icon: LucideIcons.calendar,
                  child: Column(
                    children: [
                      _infoRow('Created On', DateFormat('dd MMM yyyy').format(project.createdAt), isDark),
                      _infoRow('Deadline Date', DateFormat('dd MMM yyyy').format(project.deadline), isDark),
                      _infoRow('Status Remaining', project.deadlineLabel, isDark, isAlert: project.isOverdue),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── 2. Tasks Tab ─────────────────────────────────────────────
  Widget _buildTasksTab(ProjectModel project, bool isDark, List<EmployeeModel> employees) {
    final tasks = project.tasks;
    final dateFmt = DateFormat('dd MMM yyyy');

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Tasks (${tasks.length})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              ElevatedButton.icon(
                onPressed: () => _showAddTaskDialog(context, isDark, project, employees),
                icon: const Icon(LucideIcons.plus, size: 16),
                label: const Text('Add Task', style: TextStyle(fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (tasks.isEmpty)
            _cardContainer(
              isDark: isDark,
              child: const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Column(
                    children: [
                      Icon(LucideIcons.checkSquare, size: 40, color: Colors.grey),
                      SizedBox(height: 10),
                      Text('No tasks added yet', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      SizedBox(height: 4),
                      Text('Create your first task to track progress.', style: TextStyle(fontSize: 12.5, color: Colors.grey)),
                    ],
                  ),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: tasks.length,
              separatorBuilder: (ctx, i) => const SizedBox(height: 10),
              itemBuilder: (ctx, i) {
                final task = tasks[i];
                final isDone = task.status.toLowerCase() == 'done' || task.status.toLowerCase() == 'completed';
                final isRunning = task.status.toLowerCase() == 'running' || task.status.toLowerCase() == 'in progress';
                final taskClr = isDone ? AppColors.success : (isRunning ? const Color(0xFF3B82F6) : AppColors.warning);

                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      // Status Toggle Checkbox
                      InkWell(
                        onTap: () {
                          final nextStatus = isDone ? 'Pending' : (isRunning ? 'Done' : 'Running');
                          ref.read(projectsProvider.notifier).updateTaskStatus(project.id, task.id, nextStatus);
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: isDone ? AppColors.success : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: isDone ? AppColors.success : Colors.grey),
                          ),
                          child: isDone
                              ? const Icon(Icons.check, size: 18, color: Colors.white)
                              : null,
                        ),
                      ),
                      const SizedBox(width: 14),

                      // Title & Assignee
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              task.title,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                                decoration: isDone ? TextDecoration.lineThrough : null,
                                color: isDone ? Colors.grey : null,
                              ),
                            ),
                            if (task.description.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                task.description,
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(LucideIcons.user, size: 12, color: Colors.grey.shade400),
                                const SizedBox(width: 4),
                                Text(
                                  (task.assignedEmployeeName != null && task.assignedEmployeeName!.isNotEmpty)
                                      ? task.assignedEmployeeName!
                                      : (task.assignedTo.isNotEmpty ? task.assignedTo : 'Unassigned'),
                                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
                                ),
                                if (task.dueDate != null) ...[
                                  const SizedBox(width: 12),
                                  Icon(LucideIcons.calendar, size: 12, color: Colors.grey.shade400),
                                  const SizedBox(width: 4),
                                  Text(
                                    dateFmt.format(task.dueDate!),
                                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),

                      // Status Badge Dropdown
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: taskClr.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: task.status,
                            icon: const Icon(LucideIcons.chevronDown, size: 12),
                            isDense: true,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: taskClr),
                            items: ['Pending', 'Running', 'Done'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                            onChanged: (v) {
                              if (v != null) {
                                ref.read(projectsProvider.notifier).updateTaskStatus(project.id, task.id, v);
                              }
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),

                      // Delete Task
                      IconButton(
                        icon: const Icon(LucideIcons.trash2, size: 16, color: Colors.grey),
                        onPressed: () async {
                          final confirmed = await showDeleteConfirmationDialog(
                            context,
                            title: 'Delete Task',
                            message: 'Are you sure you want to delete this task? This action cannot be undone.',
                          );
                          if (confirmed == true) {
                            ref.read(projectsProvider.notifier).deleteTask(project.id, task.id);
                          }
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // ── 3. Team Members Tab ──────────────────────────────────────
  Widget _buildMembersTab(ProjectModel project, bool isDark, List<EmployeeModel> employees) {
    final members = project.members;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Team Members (${members.length})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              ElevatedButton.icon(
                onPressed: () => _showAddMemberDialog(context, isDark, project, employees),
                icon: const Icon(LucideIcons.userPlus, size: 16),
                label: const Text('Add Member', style: TextStyle(fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (members.isEmpty)
            _cardContainer(
              isDark: isDark,
              child: const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Column(
                    children: [
                      Icon(LucideIcons.users, size: 40, color: Colors.grey),
                      SizedBox(height: 10),
                      Text('No team members assigned', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      SizedBox(height: 4),
                      Text('Assign employees to collaborate on this project.', style: TextStyle(fontSize: 12.5, color: Colors.grey)),
                    ],
                  ),
                ),
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 340,
                mainAxisExtent: 80,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
              ),
              itemCount: members.length,
              itemBuilder: (ctx, i) {
                final m = members[i];
                final initial = m.employeeName.isNotEmpty ? m.employeeName[0].toUpperCase() : 'M';

                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                        child: Text(initial, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(m.employeeName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 2),
                            Text(m.role, style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500)),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.userMinus, size: 16, color: Colors.grey),
                        onPressed: () {
                          ref.read(projectsProvider.notifier).removeMember(project.id, m.employeeId);
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // ── 4. Activity History Tab ──────────────────────────────────
  Widget _buildActivityTab(ProjectModel project, bool isDark) {
    final logs = project.activityLogs;
    final timeFmt = DateFormat('dd MMM yyyy, hh:mm a');

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Activity History (${logs.length})',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),

          if (logs.isEmpty)
            _cardContainer(
              isDark: isDark,
              child: const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('No activity records logged yet.', style: TextStyle(color: Colors.grey)),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: logs.length,
              separatorBuilder: (ctx, i) => const SizedBox(height: 10),
              itemBuilder: (ctx, i) {
                final log = logs[i];
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(LucideIcons.history, size: 15, color: AppColors.primary),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(log.action, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                            const SizedBox(height: 2),
                            Text(
                              'By ${log.performedBy} · ${timeFmt.format(log.createdAt)}',
                              style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // ── Dialogs & Helpers ────────────────────────────────────────
  Widget _headerStat(String label, String value, IconData icon, bool isDark, {String? subtitle, bool isAlert = false}) {
    return Expanded(
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isAlert ? AppColors.error.withValues(alpha: 0.1) : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.shade100),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 16, color: isAlert ? AppColors.error : AppColors.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: isAlert ? AppColors.error : null,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null)
                  Text(subtitle, style: TextStyle(fontSize: 10, color: isAlert ? AppColors.error : Colors.grey)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _cardContainer({required bool isDark, String? title, IconData? icon, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: AppColors.primary),
                  const SizedBox(width: 8),
                ],
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 14),
          ],
          child,
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value, bool isDark, {bool isAlert = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 12.5, color: Colors.grey.shade500)),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
              color: isAlert ? AppColors.error : null,
            ),
          ),
        ],
      ),
    );
  }

  void _showAddTaskDialog(BuildContext context, bool isDark, ProjectModel project, List<EmployeeModel> employees) {
    final titleC = TextEditingController();
    final descC = TextEditingController();
    String? assignedTo;
    String? assignedName;
    String priority = 'Medium';
    DateTime dueDate = DateTime.now().add(const Duration(days: 7));

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Add Project Task', style: TextStyle(fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleC,
                    decoration: const InputDecoration(labelText: 'Task Title *', prefixIcon: Icon(LucideIcons.checkSquare, size: 18)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descC,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Task Description', prefixIcon: Icon(LucideIcons.fileText, size: 18)),
                  ),
                  const SizedBox(height: 12),
                  Builder(
                    builder: (context) {
                      final uniqueEmps = <String, EmployeeModel>{};
                      for (final e in employees) {
                        if (e.name.isNotEmpty) uniqueEmps[e.name] = e;
                      }
                      return DropdownButtonFormField<String>(
                        decoration: const InputDecoration(labelText: 'Assign Employee', prefixIcon: Icon(LucideIcons.user, size: 18)),
                        items: uniqueEmps.values.map((e) => DropdownMenuItem(value: e.name, child: Text('${e.name} (${e.employeeId})'))).toList(),
                        onChanged: (v) {
                          if (v != null) {
                            final emp = uniqueEmps[v];
                            setS(() {
                              assignedName = v;
                              if (emp != null) {
                                assignedTo = emp.employeeId.isNotEmpty ? emp.employeeId : emp.id;
                              }
                            });
                          }
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: priority,
                    decoration: const InputDecoration(labelText: 'Priority', prefixIcon: Icon(LucideIcons.alertCircle, size: 18)),
                    items: ['Low', 'Medium', 'High', 'Urgent'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                    onChanged: (v) => setS(() => priority = v ?? priority),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
              onPressed: () async {
                if (titleC.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                final task = ProjectTask(
                  id: '',
                  projectId: project.id,
                  title: titleC.text.trim(),
                  description: descC.text.trim(),
                  assignedTo: assignedTo ?? '',
                  assignedEmployeeName: assignedName,
                  priority: priority,
                  status: 'Pending',
                  createdAt: DateTime.now(),
                  dueDate: dueDate,
                );
                await ref.read(projectsProvider.notifier).addTask(project.id, task);
              },
              child: const Text('Add Task'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddMemberDialog(BuildContext context, bool isDark, ProjectModel project, List<EmployeeModel> employees) {
    String? selectedEmpId;
    String? selectedEmpName;
    String role = 'Member';

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Add Team Member', style: TextStyle(fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Builder(
                  builder: (context) {
                    final uniqueEmps = <String, EmployeeModel>{};
                    for (final e in employees) {
                      if (e.name.isNotEmpty) uniqueEmps[e.name] = e;
                    }
                    return DropdownButtonFormField<String>(
                      decoration: const InputDecoration(labelText: 'Select Employee *', prefixIcon: Icon(LucideIcons.user, size: 18)),
                      items: uniqueEmps.values.map((e) => DropdownMenuItem(value: e.name, child: Text('${e.name} (${e.designation})'))).toList(),
                      onChanged: (v) {
                        if (v != null) {
                          final emp = uniqueEmps[v];
                          setS(() {
                            selectedEmpName = v;
                            if (emp != null) {
                              selectedEmpId = emp.employeeId.isNotEmpty ? emp.employeeId : emp.id;
                            }
                          });
                        }
                      },
                    );
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: role,
                  decoration: const InputDecoration(labelText: 'Role in Project', prefixIcon: Icon(LucideIcons.briefcase, size: 18)),
                  items: ['Member', 'Developer', 'Designer', 'QA', 'Lead'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                  onChanged: (v) => setS(() => role = v ?? role),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
              onPressed: () async {
                if (selectedEmpId == null) return;
                Navigator.pop(ctx);
                await ref.read(projectsProvider.notifier).addMember(project.id, selectedEmpId!, selectedEmpName ?? '', role: role);
              },
              child: const Text('Add Member'),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditDialog(BuildContext context, bool isDark, ProjectModel project, List<EmployeeModel> employees) {
    final formKey = GlobalKey<FormState>();
    final nameC = TextEditingController(text: project.projectName);
    final clientC = TextEditingController(text: project.clientName);
    final companyC = TextEditingController(text: project.companyName);
    final budgetC = TextEditingController(text: project.budget.toStringAsFixed(0));
    final descC = TextEditingController(text: project.description);

    String? selectedManagerId = project.managerId;
    String? selectedManagerName = project.manager;
    String status = project.status;
    String priority = project.priority;
    DateTime deadline = project.deadline;
    final dateFmt = DateFormat('dd MMM yyyy');

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(24),
          child: Container(
            width: 560,
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E2D) : Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(LucideIcons.edit2, color: AppColors.primary, size: 22),
                        ),
                        const SizedBox(width: 14),
                        const Text('Edit Project', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                        const Spacer(),
                        IconButton(icon: const Icon(LucideIcons.x, size: 18), onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: nameC,
                      decoration: const InputDecoration(labelText: 'Project Name *', prefixIcon: Icon(LucideIcons.folder, size: 18)),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: clientC,
                            decoration: const InputDecoration(labelText: 'Client Name *', prefixIcon: Icon(LucideIcons.user, size: 18)),
                            validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: companyC,
                            decoration: const InputDecoration(labelText: 'Company Name *', prefixIcon: Icon(LucideIcons.building, size: 18)),
                            validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Builder(
                      builder: (context) {
                        final uniqueEmps = <String, EmployeeModel>{};
                        for (final e in employees) {
                          if (e.name.isNotEmpty) uniqueEmps[e.name] = e;
                        }
                        final managerItems = uniqueEmps.values.map((e) => DropdownMenuItem(
                          value: e.name,
                          child: Text('${e.name} (${e.designation.isNotEmpty ? e.designation : e.role})'),
                        )).toList();

                        if (selectedManagerName != null &&
                            selectedManagerName!.isNotEmpty &&
                            !uniqueEmps.containsKey(selectedManagerName)) {
                          managerItems.insert(
                            0,
                            DropdownMenuItem(
                              value: selectedManagerName,
                              child: Text('$selectedManagerName (Current)'),
                            ),
                          );
                        }

                        final effectiveManagerValue = (selectedManagerName != null &&
                                selectedManagerName!.isNotEmpty &&
                                managerItems.any((item) => item.value == selectedManagerName))
                            ? selectedManagerName
                            : (managerItems.isNotEmpty ? managerItems.first.value : null);

                        return DropdownButtonFormField<String>(
                          value: effectiveManagerValue,
                          decoration: const InputDecoration(labelText: 'Project Manager *', prefixIcon: Icon(LucideIcons.userCheck, size: 18)),
                          items: managerItems,
                          onChanged: (v) {
                            if (v != null) {
                              final emp = uniqueEmps[v];
                              setS(() {
                                selectedManagerName = v;
                                if (emp != null) {
                                  selectedManagerId = emp.employeeId.isNotEmpty ? emp.employeeId : emp.id;
                                }
                              });
                            }
                          },
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: budgetC,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Budget (₹) *', prefixIcon: Icon(LucideIcons.indianRupee, size: 18)),
                            validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: deadline,
                                firstDate: DateTime.now().subtract(const Duration(days: 365)),
                                lastDate: DateTime.now().add(const Duration(days: 3650)),
                              );
                              if (picked != null) setS(() => deadline = picked);
                            },
                            child: InputDecorator(
                              decoration: const InputDecoration(labelText: 'Deadline *', prefixIcon: Icon(LucideIcons.calendar, size: 18)),
                              child: Text(dateFmt.format(deadline), style: const TextStyle(fontSize: 13)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: ['Pending', 'Running', 'Done'].contains(status) ? status : 'Pending',
                            decoration: const InputDecoration(labelText: 'Status', prefixIcon: Icon(LucideIcons.activity, size: 18)),
                            items: ['Pending', 'Running', 'Done'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                            onChanged: (v) => setS(() => status = v ?? status),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: ['Low', 'Medium', 'High', 'Urgent'].contains(priority) ? priority : 'Medium',
                            decoration: const InputDecoration(labelText: 'Priority', prefixIcon: Icon(LucideIcons.alertCircle, size: 18)),
                            items: ['Low', 'Medium', 'High', 'Urgent'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                            onChanged: (v) => setS(() => priority = v ?? priority),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: descC,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: 'Description', prefixIcon: Icon(LucideIcons.fileText, size: 18)),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                            onPressed: () async {
                              if (!formKey.currentState!.validate()) return;
                              Navigator.pop(ctx);
                              await ref.read(projectsProvider.notifier).updateProject(project.id, {
                                'name': nameC.text.trim(),
                                'client_name': clientC.text.trim(),
                                'company_name': companyC.text.trim(),
                                'manager_id': selectedManagerId,
                                'manager_name': selectedManagerName ?? project.manager,
                                'budget': double.tryParse(budgetC.text) ?? project.budget,
                                'deadline': deadline.toIso8601String(),
                                'status': status,
                                'priority': priority,
                                'description': descC.text.trim(),
                              });
                            },
                            child: const Text('Save Changes'),
                          ),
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
    );
  }

  void _toggleArchive(ProjectModel project) async {
    if (project.isArchived) {
      await ref.read(projectsProvider.notifier).unarchiveProject(project.id);
    } else {
      await ref.read(projectsProvider.notifier).archiveProject(project.id);
    }
  }

  void _confirmDelete(BuildContext context, ProjectModel project) async {
    final confirmed = await showDeleteConfirmationDialog(
      context,
      title: 'Delete Project?',
      message: 'Are you sure you want to permanently delete "${project.projectName}"?',
    );

    if (confirmed == true && mounted) {
      await ref.read(projectsProvider.notifier).deleteProject(project.id);
      if (context.mounted) context.pop();
    }
  }
}
