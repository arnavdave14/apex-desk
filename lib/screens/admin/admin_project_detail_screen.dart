import 'package:flutter/material.dart';
import '../../widgets/common/custom_overlay_dropdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';
import '../../models/project_model.dart';
import '../../models/project_status.dart';
import '../../models/project_task_model.dart';
import '../shared/project_documents_screen.dart';
import '../../providers/projects_provider.dart';
import '../../providers/project_task_provider.dart';
import '../../providers/employees_provider.dart';
import '../../providers/inquiry_provider.dart';
import '../../providers/settings_provider.dart';
import '../../utils/pdf_generator.dart';

import '../../utils/workspace_utils.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';
import '../../widgets/project/project_chat_drawer.dart';
import '../../widgets/project/project_kanban_board.dart';
import '../../widgets/common/apex_action_menu.dart';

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
  return ProjectStatus.fromString(status).color;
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
                onPressed: () { if (context.canPop()) context.pop(); },
                icon: Icon(
                  LucideIcons.arrowLeft,
                  size: 16,
                  color: isDark ? AppColors.primaryLight : AppColors.primary,
                ),
                label: Text(
                  'Go Back',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppColors.primaryLight : AppColors.primary,
                  ),
                ),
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
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999)),
                  elevation: 0,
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
    final currencyFmt = NumberFormat.currency(symbol: '₹', decimalDigits: 0, locale: 'en_IN');
    final dateFmt = DateFormat('dd MMM yyyy');

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      body: CustomScrollView(
        slivers: [
          // ── App Bar & Header ──────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Back Button & Breadcrumbs
                  Row(
                    children: [
                      InkWell(
                        onTap: () { if (context.canPop()) context.pop(); },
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
                    padding: const EdgeInsets.all(16),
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
                              width: 44,
                              height: 44,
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
                                  fontSize: 18,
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
                                            fontSize: 18,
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
                                          project.canonicalStatus.displayName,
                                          style: TextStyle(color: statusClr, fontWeight: FontWeight.bold, fontSize: 11.5),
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
                                Material(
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
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(LucideIcons.messageSquare, size: 15, color: AppColors.primary),
                                          SizedBox(width: 7),
                                          Text(
                                            'Project Chat',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => ProjectDocumentsScreen(
                                          projectId: project.id,
                                          projectName: project.projectName,
                                        ),
                                      ),
                                    );
                                  },
                                  icon: Icon(LucideIcons.fileText, size: 15, color: isDark ? Colors.white70 : const Color(0xFF475569)),
                                  label: Text('Documents', style: TextStyle(color: isDark ? Colors.white70 : const Color(0xFF475569))),
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    foregroundColor: isDark ? Colors.white70 : const Color(0xFF475569),
                                    side: BorderSide(
                                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                                      width: 1.0,
                                    ),
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                    shape: const StadiumBorder(),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: () => _showEditDialog(context, isDark, project, employees),
                                  icon: Icon(LucideIcons.edit2, size: 15, color: isDark ? Colors.white : const Color(0xFF0F172A)),
                                  label: Text('Edit Project', style: TextStyle(color: isDark ? Colors.white : const Color(0xFF0F172A))),
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                                    side: BorderSide(
                                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                                      width: 1.0,
                                    ),
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                    shape: const StadiumBorder(),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                PopupMenuButton<String>(
                                  position: PopupMenuPosition.under,
                                  icon: const Icon(LucideIcons.moreVertical, size: 18),
                                  shape: apexPopupMenuShape(isDark),
                                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                                  offset: const Offset(0, 6),
                                  onSelected: (val) {
                                    if (val == 'delete') {
                                      _confirmDelete(context, project);
                                    }
                                  },
                                  itemBuilder: (ctx) => [
                                    const PopupMenuItem(
                                      value: 'delete',
                                      padding: EdgeInsets.zero,
                                      child: ApexMenuHoverTile(
                                        label: 'Delete Project',
                                        icon: LucideIcons.trash2,
                                        isDestructive: true,
                                        isDark: true, // evaluated or uses error color
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),

                        const SizedBox(height: 14),
                        const Divider(height: 1),
                        const SizedBox(height: 12),

                        // Metric Row
                        Row(
                          children: [
                            _headerStat('Budget', currencyFmt.format(project.budget), LucideIcons.indianRupee, isDark),
                            _headerStat('Deadline', dateFmt.format(project.deadline), LucideIcons.calendar, isDark, subtitle: project.deadlineLabel, isAlert: project.isOverdue),
                            _headerStat('Tasks', '${project.completedTasks}/${project.totalTasks} Done', LucideIcons.checkSquare, isDark),
                            _headerStat('Team Members', '${project.memberCount} Members', LucideIcons.users, isDark),
                          ],
                        ),

                        const SizedBox(height: 14),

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
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                  ),
                                ),
                                Text(
                                  '${project.calculatedProgress.toStringAsFixed(0)}%',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.bold,
                                    color: project.calculatedProgress >= 100 ? AppColors.success : AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: project.progressFraction,
                                minHeight: 6,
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

                  const SizedBox(height: 12),

                  // Custom Animated Tab Bar
                  LayoutBuilder(
                    builder: (context, constraints) {
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minWidth: constraints.maxWidth),
                          child: Center(
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 24),
                              constraints: BoxConstraints(
                                minWidth: (constraints.maxWidth - 48).clamp(0.0, double.infinity),
                              ),
                              padding: const EdgeInsets.all(4),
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
                                    isActive: _tabController.index == 0,
                                    onTap: () => _switchTab(0),
                                  ),
                                  _AnimatedTabButton(
                                    title: 'Tasks (${project.tasks.length})',
                                    isActive: _tabController.index == 1,
                                    onTap: () => _switchTab(1),
                                  ),
                                  _AnimatedTabButton(
                                    title: 'Team Members (${project.members.length})',
                                    isActive: _tabController.index == 2,
                                    onTap: () => _switchTab(2),
                                  ),
                                  _AnimatedTabButton(
                                    title: 'Activity History (${project.activityLogs.length})',
                                    isActive: _tabController.index == 3,
                                    onTap: () => _switchTab(3),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),

          // ── Tab Views ────────────────────────────────────────────────
          SliverToBoxAdapter(
            child: AnimatedBuilder(
              animation: _tabController,
              builder: (context, _) {
                final index = _tabController.index;
                Widget activeTab;
                if (index == 0) {
                  activeTab = _buildOverviewTab(project, isDark);
                } else if (index == 1) {
                  activeTab = _buildTasksTab(project, isDark, employees);
                } else if (index == 2) {
                  activeTab = _buildMembersTab(project, isDark, employees);
                } else {
                  activeTab = _buildActivityTab(project, isDark);
                }

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: AnimatedSwitcher(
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
                      key: ValueKey<int>(index),
                      child: activeTab,
                    ),
                  ),
                );
              },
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

    return Padding(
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
                        OutlinedButton.icon(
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
                          icon: Icon(LucideIcons.download, size: 14, color: isDark ? Colors.white : const Color(0xFF0F172A)),
                          label: Text('Download PDF', style: TextStyle(color: isDark ? Colors.white : const Color(0xFF0F172A))),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                            side: BorderSide(
                              color: isDark ? Colors.white70 : const Color(0xFF475569),
                              width: 1.0,
                            ),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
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
          const SizedBox(height: 12),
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
    final liveTasks = ref.watch(tasksForProjectProvider(project.id));
    final displayTasks = liveTasks.isNotEmpty ? liveTasks : project.tasks;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: ProjectKanbanBoard(
        projectId: project.id,
        tasks: displayTasks,
        isAdmin: true,
        onAddTask: () => _showAddTaskDialog(context, isDark, project, employees),
        onTaskStatusChanged: (taskId, newStatus, {notes}) async {
          await ref.read(projectTasksProvider.notifier).updateTaskStatus(taskId, newStatus);
          await ref.read(projectsProvider.notifier).loadProjectDetail(project.id);
        },
        onDeleteTask: (taskId) async {
          final confirmed = await showDeleteConfirmationDialog(
            context,
            title: 'Delete Task',
            message: 'Are you sure you want to delete this task? This action cannot be undone.',
          );
          if (confirmed == true) {
            await ref.read(projectsProvider.notifier).deleteTask(project.id, taskId);
            ref.read(projectTasksProvider.notifier).refresh();
          }
        },
      ),
    );
  }

  // ── 3. Team Members Tab ──────────────────────────────────────
  Widget _buildMembersTab(ProjectModel project, bool isDark, List<EmployeeModel> employees) {
    final members = project.members;

    return Padding(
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
              OutlinedButton.icon(
                onPressed: () => _showAddMemberDialog(context, isDark, project, employees),
                icon: Icon(LucideIcons.userPlus, size: 16, color: isDark ? Colors.white : const Color(0xFF0F172A)),
                label: Text('Add Member', style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : const Color(0xFF0F172A))),
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                  side: BorderSide(
                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                    width: 1.0,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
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

                // Look up actual employee designation
                final emp = employees.where((e) =>
                  e.employeeId == m.employeeId || e.id == m.employeeId
                ).firstOrNull;
                final designation = emp?.designation.trim() ?? '';
                final projectRole = m.role.trim();
                final subtitle = () {
                  if (designation.isEmpty) return projectRole.isNotEmpty ? projectRole : 'Team Member';
                  if (projectRole.isEmpty || projectRole.toLowerCase() == 'member') return designation;
                  if (designation.toLowerCase() == projectRole.toLowerCase()) return projectRole;
                  return '$projectRole · $designation';
                }();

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
                            Text(subtitle, style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500), maxLines: 1, overflow: TextOverflow.ellipsis),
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

    return Padding(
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
            alignment: Alignment.center,
            child: Icon(icon, size: 20, color: isAlert ? AppColors.error : AppColors.primary),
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
    final nextNumber = project.tasks.length + 1;
    final codeC = TextEditingController(text: 'TASK-$nextNumber');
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
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 130,
                        child: TextField(
                          controller: codeC,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                          decoration: const InputDecoration(
                            labelText: 'Task Code / #',
                            hintText: 'e.g. TASK-1',
                            prefixIcon: Icon(LucideIcons.hash, size: 16),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: titleC,
                          decoration: const InputDecoration(
                            labelText: 'Task Title *',
                            prefixIcon: Icon(LucideIcons.checkSquare, size: 18),
                          ),
                        ),
                      ),
                    ],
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
                      return CustomOverlayDropdown<String>(
                        label: 'Assign Employee',
                        value: assignedName,
                        items: uniqueEmps.keys.toList(),
                        itemLabel: (v) {
                          final e = uniqueEmps[v]!;
                          return '${e.name} (${e.employeeId})';
                        },
                        prefixIcon: LucideIcons.user,
                        isDark: Theme.of(context).brightness == Brightness.dark,
                        onChanged: (v) {
                          final emp = uniqueEmps[v];
                          setS(() {
                            assignedName = v;
                            if (emp != null) {
                              assignedTo = emp.employeeId.isNotEmpty ? emp.employeeId : emp.id;
                            }
                          });
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  CustomOverlayDropdown<String>(
                    label: 'Priority',
                    value: priority,
                    items: const ['Low', 'Medium', 'High', 'Urgent'],
                    itemLabel: (s) => s,
                    prefixIcon: LucideIcons.alertCircle,
                    isDark: Theme.of(context).brightness == Brightness.dark,
                    onChanged: (v) => setS(() => priority = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: isDark ? Colors.white70 : const Color(0xFF475569),
                side: BorderSide(
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                  width: 1.0,
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              ),
              child: const Text('Cancel'),
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                side: BorderSide(
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                  width: 1.0,
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              ),
              onPressed: () async {
                final rawTitle = titleC.text.trim();
                if (rawTitle.isEmpty) return;
                Navigator.pop(ctx);
                final code = codeC.text.trim();
                final fullTitle = code.isNotEmpty ? '[$code] $rawTitle' : rawTitle;

                final task = ProjectTask(
                  id: '',
                  projectId: project.id,
                  title: fullTitle,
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
                    return CustomOverlayDropdown<String>(
                      label: 'Select Employee *',
                      value: selectedEmpName,
                      items: uniqueEmps.keys.toList(),
                      itemLabel: (v) {
                        final e = uniqueEmps[v]!;
                        return '${e.name} (${e.designation})';
                      },
                      prefixIcon: LucideIcons.user,
                      isDark: Theme.of(context).brightness == Brightness.dark,
                      onChanged: (v) {
                        final emp = uniqueEmps[v];
                        setS(() {
                          selectedEmpName = v;
                          if (emp != null) {
                            selectedEmpId = emp.employeeId.isNotEmpty ? emp.employeeId : emp.id;
                          }
                        });
                      },
                    );
                  },
                ),
                const SizedBox(height: 12),
                CustomOverlayDropdown<String>(
                  label: 'Role in Project',
                  value: role,
                  items: const ['Member', 'Developer', 'Designer', 'QA', 'Team Lead', 'Manager', 'Co-Manager', 'Project Manager'],
                  itemLabel: (s) => s,
                  prefixIcon: LucideIcons.briefcase,
                  isDark: Theme.of(context).brightness == Brightness.dark,
                  onChanged: (v) => setS(() => role = v),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: isDark ? Colors.white70 : const Color(0xFF475569),
                side: BorderSide(
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                  width: 1.0,
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              ),
              child: const Text('Cancel'),
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                side: BorderSide(
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                  width: 1.0,
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              ),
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
                        final managerItems = uniqueEmps.keys.toList();
                        
                        if (selectedManagerName != null &&
                            selectedManagerName!.isNotEmpty &&
                            !uniqueEmps.containsKey(selectedManagerName)) {
                          managerItems.insert(0, selectedManagerName!);
                        }

                        final effectiveManagerValue = (selectedManagerName != null &&
                                selectedManagerName!.isNotEmpty &&
                                managerItems.contains(selectedManagerName))
                            ? selectedManagerName
                            : (managerItems.isNotEmpty ? managerItems.first : null);

                        return CustomOverlayDropdown<String>(
                          label: 'Project Manager *',
                          value: effectiveManagerValue,
                          items: managerItems,
                          itemLabel: (v) {
                            if (v == selectedManagerName && !uniqueEmps.containsKey(v)) {
                              return '$v (Current)';
                            }
                            final e = uniqueEmps[v];
                            if (e != null) {
                              return '${e.name} (${e.designation.isNotEmpty ? e.designation : e.role})';
                            }
                            return v;
                          },
                          prefixIcon: LucideIcons.userCheck,
                          isDark: Theme.of(context).brightness == Brightness.dark,
                          onChanged: (v) {
                            final emp = uniqueEmps[v];
                            setS(() {
                              selectedManagerName = v;
                              if (emp != null) {
                                selectedManagerId = emp.employeeId.isNotEmpty ? emp.employeeId : emp.id;
                              }
                            });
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
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              foregroundColor: isDark ? Colors.white70 : const Color(0xFF475569),
                              side: BorderSide(
                                color: isDark ? Colors.white70 : const Color(0xFF475569),
                                width: 1.0,
                              ),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                            ),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                              side: BorderSide(
                                color: isDark ? Colors.white70 : const Color(0xFF475569),
                                width: 1.0,
                              ),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                            ),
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

  // ignore: unused_element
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
      if (context.mounted && context.canPop()) context.pop();
    }
  }
}

class _AnimatedTabButton extends StatefulWidget {
  final String title;
  final bool isActive;
  final VoidCallback onTap;
  
  const _AnimatedTabButton({required this.title, required this.isActive, required this.onTap});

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
      onEnter: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _isHovered = true); }); },
      onExit: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _isHovered = false); }); },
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
