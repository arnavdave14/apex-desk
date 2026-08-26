import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_colors.dart';
import '../../models/project_model.dart';
import '../../providers/projects_provider.dart';
import '../../providers/employees_provider.dart';
import '../../widgets/project/project_chat_drawer.dart';
import '../../providers/project_chat_provider.dart';
import '../../utils/workspace_utils.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';

// ─── Gradient palette for project avatars ────────────────────
const _projectGradients = [
  [Color(0xFF6366F1), Color(0xFF8B5CF6)], // Indigo-Purple
  [Color(0xFF3B82F6), Color(0xFF06B6D4)], // Blue-Cyan
  [Color(0xFF10B981), Color(0xFF34D399)], // Emerald
  [Color(0xFFF59E0B), Color(0xFFF97316)], // Amber-Orange
  [Color(0xFFEC4899), Color(0xFFF43F5E)], // Pink-Rose
  [Color(0xFF8B5CF6), Color(0xFFD946EF)], // Purple-Fuchsia
  [Color(0xFF14B8A6), Color(0xFF0EA5E9)], // Teal-Sky
  [Color(0xFF64748B), Color(0xFF475569)], // Slate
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

// =============================================================
// Main Screen
// =============================================================
class AdminProjectsScreen extends ConsumerStatefulWidget {
  final String? targetId;

  const AdminProjectsScreen({super.key, this.targetId});

  @override
  ConsumerState<AdminProjectsScreen> createState() =>
      _AdminProjectsScreenState();
}

class _AdminProjectsScreenState extends ConsumerState<AdminProjectsScreen> {
  String _filterStatus = 'All'; // 'All', 'Running', 'Pending', 'Done', 'Archived'
  String _searchQuery = '';
  String? _filterManager;
  String _sortBy = 'Recently Created';
  bool _isGridView = true;
  final TextEditingController _searchController = TextEditingController();
  final Map<String, GlobalKey> _projectKeys = {};
  String? _processedTargetId;

  @override
  void initState() {
    super.initState();
    _checkTargetId();
  }

  @override
  void didUpdateWidget(covariant AdminProjectsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkTargetId();
  }

  void _checkTargetId() {
    final targetId = widget.targetId;
    if (targetId != null && targetId.isNotEmpty && targetId != _processedTargetId) {
      _processedTargetId = targetId;
      _filterStatus = 'All';
      _searchQuery = '';
      _filterManager = null;
      _searchController.clear();

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final allProjects = ref.read(projectsProvider);
        final exists = allProjects.any((p) => p.id == targetId);
        if (!exists) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Related project is no longer available.'),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }
        final key = _projectKeys[targetId];
        if (key?.currentContext != null) {
          Scrollable.ensureVisible(
            key!.currentContext!,
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
            alignment: 0.3,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<ProjectModel> _filterAndSort(List<ProjectModel> all) {
    var list = all;

    // Filter by status / archive
    if (_filterStatus == 'Archived') {
      list = list.where((p) => p.isArchived).toList();
    } else {
      list = list.where((p) => !p.isArchived).toList();
      if (_filterStatus != 'All') {
        list = list.where((p) => p.status.toLowerCase() == _filterStatus.toLowerCase()).toList();
      }
    }

    // Filter by manager
    if (_filterManager != null && _filterManager != 'All Managers') {
      list = list.where((p) => p.manager == _filterManager).toList();
    }

    // Search
    final q = _searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list.where((p) {
        return p.projectName.toLowerCase().contains(q) ||
            p.clientName.toLowerCase().contains(q) ||
            p.companyName.toLowerCase().contains(q) ||
            p.manager.toLowerCase().contains(q);
      }).toList();
    }

    // Sort
    list = List.of(list);
    switch (_sortBy) {
      case 'Deadline':
        list.sort((a, b) => a.deadline.compareTo(b.deadline));
        break;
      case 'Budget High → Low':
        list.sort((a, b) => b.budget.compareTo(a.budget));
        break;
      case 'Budget Low → High':
        list.sort((a, b) => a.budget.compareTo(b.budget));
        break;
      case 'Progress':
        list.sort((a, b) => b.progress.compareTo(a.progress));
        break;
      case 'Project Name':
        list.sort((a, b) => a.projectName.toLowerCase().compareTo(b.projectName.toLowerCase()));
        break;
      case 'Recently Created':
      default:
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
    }

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allProjects = ref.watch(projectsProvider);
    final employees = ref.watch(employeesProvider);
    final filtered = _filterAndSort(allProjects);

    // KPI counts (only for active projects)
    final activeProjects = allProjects.where((p) => !p.isArchived).toList();
    final totalCount = activeProjects.length;
    final pendingCount = activeProjects.where((p) => p.status.toLowerCase() == 'pending').length;
    final runningCount = activeProjects.where((p) => p.status.toLowerCase() == 'running' || p.status.toLowerCase() == 'in progress').length;
    final completedCount = activeProjects.where((p) => p.status.toLowerCase() == 'completed' || p.status.toLowerCase() == 'done').length;
    final totalBudget = activeProjects.fold<double>(0.0, (sum, p) => sum + p.budget);

    return RefreshIndicator(
      onRefresh: () => ref.read(projectsProvider.notifier).refresh(),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          // ── 1. Scrollable Top Header & KPI Section ───────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Title & New Project Button
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Projects',
                            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Track active projects, deadlines, and team progress.',
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                  color: isDark
                                      ? AppColors.textSecondaryDark
                                      : AppColors.textSecondaryLight,
                                ),
                          ),
                        ],
                      ),
                      _GlassNewProjectButton(
                        onPressed: () => _showAddProjectDialog(context, isDark, employees),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Compact KPI Row (5 Cards)
                  _buildKpiRow(context, isDark, totalCount, pendingCount, runningCount, completedCount, totalBudget),
                ],
              ),
            ),
          ),

          // ── 2. Sticky Toolbar (~60px) ─────────────────────────────
          SliverPersistentHeader(
            pinned: true,
            delegate: _StickyToolbarDelegate(
              isDark: isDark,
              searchController: _searchController,
              searchQuery: _searchQuery,
              sortBy: _sortBy,
              isGridView: _isGridView,
              onSearchChanged: (q) => setState(() => _searchQuery = q),
              onSortChanged: (s) => setState(() => _sortBy = s),
              onViewToggle: (grid) => setState(() => _isGridView = grid),
            ),
          ),

          // ── 3. Project Content (Grid or List) ────────────────────────
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            sliver: filtered.isEmpty
                ? SliverToBoxAdapter(
                    child: _buildEmptyState(isDark, employees),
                  )
                : _isGridView
                    ? _buildResponsiveGrid(filtered, isDark, employees)
                    : SliverToBoxAdapter(
                        child: _buildListView(filtered, isDark, employees),
                      ),
          ),
        ],
      ),
    );
  }

  // ── KPI Row ──────────────────────────────────────────────────
  Widget _buildKpiRow(
    BuildContext context,
    bool isDark,
    int total,
    int pending,
    int running,
    int completed,
    double totalBudget,
  ) {
    final formattedBudget = totalBudget >= 100000 
        ? '₹${(totalBudget / 100000).toStringAsFixed(totalBudget % 100000 == 0 ? 0 : 2)}L'
        : NumberFormat.currency(symbol: '₹', decimalDigits: 0, locale: 'en_IN').format(totalBudget);

    final kpis = [
      ('Total Projects', '$total', const Color(0xFF6366F1), LucideIcons.folder, 'All', true),
      ('Pending', '$pending', const Color(0xFFF59E0B), LucideIcons.clock, 'Pending', true),
      ('Running', '$running', const Color(0xFF3B82F6), LucideIcons.playCircle, 'Running', true),
      ('Completed', '$completed', const Color(0xFF10B981), LucideIcons.checkCircle2, 'Completed', true),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 900;
        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...kpis.asMap().entries.map((entry) {
                final (label, value, color, icon, targetFilter, isInteractive) = entry.value;
                final isSelected = _filterStatus == targetFilter && targetFilter != 'All';
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12.0),
                    child: _ProjectSummaryCard(
                      label: label,
                      value: value,
                      icon: icon,
                      color: color,
                      targetFilter: targetFilter,
                      isSelected: isSelected,
                      isInteractive: isInteractive,
                      isDark: isDark,
                      onTap: () => setState(() => _filterStatus = isSelected ? 'All' : targetFilter),
                    ),
                  ),
                );
              }),
              Expanded(
                child: _ExpandableTotalBudgetCard(
                  formattedBudget: formattedBudget,
                  isDark: isDark,
                ),
              ),
            ],
          );
        } else {
          final itemWidth = (constraints.maxWidth - 12) / 2;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              ...kpis.map((kpi) {
                final (label, value, color, icon, targetFilter, isInteractive) = kpi;
                final isSelected = _filterStatus == targetFilter && targetFilter != 'All';
                return SizedBox(
                  width: itemWidth,
                  child: _ProjectSummaryCard(
                    label: label,
                    value: value,
                    icon: icon,
                    color: color,
                    targetFilter: targetFilter,
                    isSelected: isSelected,
                    isInteractive: isInteractive,
                    isDark: isDark,
                    onTap: () => setState(() => _filterStatus = isSelected ? 'All' : targetFilter),
                  ),
                );
              }),
              SizedBox(
                width: itemWidth,
                child: _ExpandableTotalBudgetCard(
                  formattedBudget: formattedBudget,
                  isDark: isDark,
                ),
              ),
            ],
          );
        }
      },
    );
  }

  // ── Responsive Grid ──────────────────────────────────────────
  Widget _buildResponsiveGrid(List<ProjectModel> list, bool isDark, List<EmployeeModel> employees) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        int crossAxisCount = 3;
        if (width < 800) {
          crossAxisCount = 1;
        } else if (width < 1200) {
          crossAxisCount = 2;
        }

        return SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 18,
            mainAxisSpacing: 18,
            mainAxisExtent: 275, // Compact card height (-20 to -25% space)
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final project = list[index];
              return _AnimatedProjectCard(
                key: _projectKeys.putIfAbsent(project.id, () => GlobalKey()),
                project: project,
                index: index,
                isDark: isDark,
                employees: employees,
                onEdit: () => _showEditProjectDialog(context, isDark, project, employees),
                onArchive: () => _toggleArchiveProject(project),
                onDelete: () => _confirmDeleteProject(context, project),
              );
            },
            childCount: list.length,
          ),
        );
      },
    );
  }

  // ── List View ────────────────────────────────────────────────
  Widget _buildListView(List<ProjectModel> list, bool isDark, List<EmployeeModel> employees) {
    final currencyFmt = NumberFormat.currency(symbol: '₹', decimalDigits: 0, locale: 'en_IN');
    final dateFmt = DateFormat('dd MMM yyyy');

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: constraints.maxWidth.isFinite && constraints.maxWidth > 950.0
                      ? constraints.maxWidth
                      : 950.0,
                ),
                child: DataTable(
                  showCheckboxColumn: false,
                  headingRowHeight: 46,
                  dataRowMinHeight: 56,
                  dataRowMaxHeight: 64,
                  horizontalMargin: 20,
                  columnSpacing: 24,
                  columns: const [
                    DataColumn(label: Text('Project', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Client / Company', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Manager', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Progress', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Budget', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Deadline', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.bold))),
                  ],
                  rows: list.map((p) {
                    final statusClr = _statusColor(p.status, p.isOverdue);
                    final colors = _gradientForProject(p.projectName);

                    return DataRow(
                      onSelectChanged: (_) => context.push('/admin/projects/${p.id}'),
                      cells: [
                        DataCell(
                          Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(colors: colors),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  p.projectName.isNotEmpty ? p.projectName[0].toUpperCase() : 'P',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(width: 12),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 180),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(p.projectName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    if (p.isArchived)
                                      const Text('Archived', style: TextStyle(fontSize: 10, color: Colors.grey, fontStyle: FontStyle.italic)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 150),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(p.companyName.isNotEmpty ? p.companyName : p.clientName, style: const TextStyle(fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                                if (p.companyName.isNotEmpty && p.clientName.isNotEmpty)
                                  Text(p.clientName, style: TextStyle(fontSize: 11, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight), maxLines: 1, overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ),
                        ),
                        DataCell(Text(p.manager.isNotEmpty ? p.manager : 'Unassigned', style: const TextStyle(fontSize: 13))),
                        DataCell(
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusClr.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              p.isOverdue ? 'Overdue' : p.status,
                              style: TextStyle(color: statusClr, fontWeight: FontWeight.bold, fontSize: 11.5),
                            ),
                          ),
                        ),
                        DataCell(
                          SizedBox(
                            width: 110,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('${p.calculatedProgress.toStringAsFixed(0)}%', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                    Text('${p.completedTasks}/${p.totalTasks}', style: TextStyle(fontSize: 10, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600)),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: p.progressFraction,
                                    minHeight: 5,
                                    backgroundColor: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
                                    valueColor: AlwaysStoppedAnimation<Color>(p.progress >= 100 ? AppColors.success : AppColors.primary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        DataCell(Text(currencyFmt.format(p.budget), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(dateFmt.format(p.deadline), style: const TextStyle(fontSize: 12.5)),
                              Text(
                                p.deadlineLabel,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: p.isOverdue ? AppColors.error : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                                  fontWeight: p.isOverdue ? FontWeight.bold : FontWeight.normal,
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _ProjectChatButton(project: p, isDark: isDark),
                              const SizedBox(width: 4),
                              _ProjectCardMenu(
                                project: p,
                                isDark: isDark,
                                onEdit: () => _showEditProjectDialog(context, isDark, p, employees),
                                onArchive: () => _toggleArchiveProject(p),
                                onDelete: () => _confirmDeleteProject(context, p),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark, List<EmployeeModel> employees) {
    final isSearching = _searchQuery.isNotEmpty;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 60),
        child: Column(
          children: [
            Icon(
              isSearching ? LucideIcons.searchX : LucideIcons.folder,
              size: 56,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 16),
            Text(
              isSearching
                  ? 'No projects match your search'
                  : (_filterStatus != 'All' ? 'No $_filterStatus projects found' : 'No projects yet'),
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white70 : Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isSearching
                  ? 'Try a different project or client name.'
                  : 'Create your first project to start tracking projects,\ndeadlines and team progress.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
            if (!isSearching) ...[
              const SizedBox(height: 20),
              _GlassNewProjectButton(
                onPressed: () => _showAddProjectDialog(context, isDark, employees),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Actions ──────────────────────────────────────────────────
  void _toggleArchiveProject(ProjectModel project) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (project.isArchived) {
        await ref.read(projectsProvider.notifier).unarchiveProject(project.id);
        messenger.showSnackBar(const SnackBar(content: Text('Project unarchived'), behavior: SnackBarBehavior.floating));
      } else {
        await ref.read(projectsProvider.notifier).archiveProject(project.id);
        messenger.showSnackBar(const SnackBar(content: Text('Project archived'), behavior: SnackBarBehavior.floating));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error, behavior: SnackBarBehavior.floating));
    }
  }

  void _confirmDeleteProject(BuildContext context, ProjectModel project) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDeleteConfirmationDialog(
      context,
      title: 'Delete Project?',
      message: 'Are you sure you want to permanently delete "${project.projectName}"? All tasks and activity history will be deleted.',
    );

    if (confirmed == true && mounted) {
      try {
        await ref.read(projectsProvider.notifier).deleteProject(project.id);
        messenger.showSnackBar(
          SnackBar(content: Text('${project.projectName} deleted'), backgroundColor: AppColors.success, behavior: SnackBarBehavior.floating),
        );
      } catch (e) {
        messenger.showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error, behavior: SnackBarBehavior.floating),
        );
      }
    }
  }

  void _showAddProjectDialog(BuildContext context, bool isDark, List<EmployeeModel> employees) {
    showWorkspaceDialog(
      context: context,
      builder: (ctx) => _ProjectAddEditDialog(
        isDark: isDark,
        employees: employees,
        onSave: (p) async {
          await ref.read(projectsProvider.notifier).addProject(p);
        },
      ),
    );
  }

  void _showEditProjectDialog(BuildContext context, bool isDark, ProjectModel project, List<EmployeeModel> employees) {
    showWorkspaceDialog(
      context: context,
      builder: (ctx) => _ProjectAddEditDialog(
        isDark: isDark,
        existing: project,
        employees: employees,
        onSave: (p) async {
          await ref.read(projectsProvider.notifier).updateProject(project.id, p.toUpdateJson());
        },
      ),
    );
  }
}

// =============================================================
// Sticky Toolbar Delegate (~60px)
// =============================================================
class _StickyToolbarDelegate extends SliverPersistentHeaderDelegate {
  final bool isDark;
  final TextEditingController searchController;
  final String searchQuery;
  final String sortBy;
  final bool isGridView;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onSortChanged;
  final ValueChanged<bool> onViewToggle;

  _StickyToolbarDelegate({
    required this.isDark,
    required this.searchController,
    required this.searchQuery,
    required this.sortBy,
    required this.isGridView,
    required this.onSearchChanged,
    required this.onSortChanged,
    required this.onViewToggle,
  });

  @override
  double get minExtent => 60.0;
  @override
  double get maxExtent => 60.0;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final isPinned = shrinkOffset > 0 || overlapsContent;

    return Container(
      height: 60,
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0F172A).withValues(alpha: isPinned ? 0.95 : 1.0)
            : const Color(0xFFF8FAFC).withValues(alpha: isPinned ? 0.95 : 1.0),
        boxShadow: isPinned
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
        border: Border(
          bottom: BorderSide(
            color: isPinned
                ? (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0))
                : Colors.transparent,
          ),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          // ── Search Field (Starts from LEFT, Expanded) ────────────────
          Expanded(
            child: SizedBox(
              height: 42,
              child: TextField(
                controller: searchController,
                onChanged: onSearchChanged,
                style: TextStyle(
                  fontSize: 13.5,
                  color: isDark ? Colors.white : Colors.black87,
                ),
                decoration: InputDecoration(
                  hintText: 'Search projects by name, client, employee...',
                  hintStyle: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.grey.shade500 : Colors.grey.shade400,
                  ),
                  prefixIcon: const Icon(LucideIcons.search, size: 18),
                  suffixIcon: searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(LucideIcons.x, size: 14),
                          onPressed: () {
                            searchController.clear();
                            onSearchChanged('');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),

          // ── Sort Dropdown ────────────────────────────────────────────
          Container(
            height: 42,
            constraints: const BoxConstraints(minWidth: 180),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              ),
            ),
            child: PopupMenuButton<String>(
              position: PopupMenuPosition.under,
              offset: const Offset(0, 6),
              elevation: 8,
              constraints: const BoxConstraints(minWidth: 180),
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                ),
              ),
              onSelected: (v) => onSortChanged(v),
              itemBuilder: (context) {
                final options = [
                  'Recently Created',
                  'Deadline',
                  'Budget High → Low',
                  'Budget Low → High',
                  'Progress',
                  'Project Name',
                ];
                return options.map((s) {
                  final isSelected = s == sortBy;
                  return PopupMenuItem<String>(
                    value: s,
                    height: 38,
                    child: Text(
                      s,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                        color: isSelected
                            ? AppColors.primary
                            : (isDark ? Colors.white : Colors.black87),
                      ),
                    ),
                  );
                }).toList();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      sortBy,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      LucideIcons.chevronDown,
                      size: 14,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),

          // ── Grid / List Toggle ───────────────────────────────────────
          Container(
            height: 42,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              ),
            ),
            child: Row(
              children: [
                _viewBtn(LucideIcons.layoutGrid, isGridView, () => onViewToggle(true)),
                _viewBtn(LucideIcons.list, !isGridView, () => onViewToggle(false)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _viewBtn(IconData icon, bool selected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary.withValues(alpha: 0.15) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          icon,
          size: 17,
          color: selected ? AppColors.primary : Colors.grey,
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _StickyToolbarDelegate oldDelegate) {
    return oldDelegate.searchQuery != searchQuery ||
        oldDelegate.sortBy != sortBy ||
        oldDelegate.isGridView != isGridView ||
        oldDelegate.isDark != isDark;
  }
}

// =============================================================
// Animated Project Card (Compact Height)
// =============================================================
class _AnimatedProjectCard extends StatefulWidget {
  final ProjectModel project;
  final int index;
  final bool isDark;
  final List<EmployeeModel> employees;
  final VoidCallback onEdit;
  final VoidCallback onArchive;
  final VoidCallback onDelete;

  const _AnimatedProjectCard({
    super.key,
    required this.project,
    required this.index,
    required this.isDark,
    required this.employees,
    required this.onEdit,
    required this.onArchive,
    required this.onDelete,
  });

  @override
  State<_AnimatedProjectCard> createState() => _AnimatedProjectCardState();
}

class _AnimatedProjectCardState extends State<_AnimatedProjectCard>
    with SingleTickerProviderStateMixin {
  bool _isHovered = false;
  late AnimationController _entranceCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _fadeAnim = CurvedAnimation(parent: _entranceCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero)
        .animate(CurvedAnimation(parent: _entranceCtrl, curve: Curves.easeOutCubic));

    Future.delayed(Duration(milliseconds: 40 * math.min(widget.index, 8)), () {
      if (mounted) _entranceCtrl.forward();
    });
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    final isDark = widget.isDark;
    final colors = _gradientForProject(p.projectName);
    final statusClr = _statusColor(p.status, p.isOverdue);
    final currencyFmt = NumberFormat.currency(symbol: '₹', decimalDigits: 0, locale: 'en_IN');
    final dateFmt = DateFormat('dd MMM yyyy');

    final managerInitial = p.manager.isNotEmpty ? p.manager[0].toUpperCase() : 'U';

    return FadeTransition(
      opacity: _fadeAnim,
      child: SlideTransition(
        position: _slideAnim,
        child: MouseRegion(
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(0, _isHovered ? -3.5 : 0, 0),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _isHovered
                    ? AppColors.primary.withValues(alpha: 0.45)
                    : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                width: _isHovered ? 1.5 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: isDark ? (_isHovered ? 0.35 : 0.18) : (_isHovered ? 0.10 : 0.04),
                  ),
                  blurRadius: _isHovered ? 16 : 8,
                  offset: Offset(0, _isHovered ? 6 : 2),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => context.push('/admin/projects/${p.id}'),
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // ── Top Header Row (Icon + Title + Company + Status + Menu)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Project Avatar
                          AnimatedScale(
                            scale: _isHovered ? 1.05 : 1.0,
                            duration: const Duration(milliseconds: 180),
                            child: Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: colors,
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: colors.first.withValues(alpha: 0.3),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                p.projectName.isNotEmpty ? p.projectName[0].toUpperCase() : 'P',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Title & Client/Company
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.projectName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14.5,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  p.companyName.isNotEmpty ? p.companyName : p.clientName,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),

                          // Status Badge
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusClr.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: statusClr.withValues(alpha: 0.25)),
                            ),
                            child: Text(
                              p.isOverdue ? 'Overdue' : p.status,
                              style: TextStyle(
                                color: statusClr,
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                            ),
                          ),

                          const SizedBox(width: 6),

                          // Project Chat Button
                          _ProjectChatButton(project: p, isDark: isDark),

                          // 3-Dots Menu
                          _ProjectCardMenu(
                            project: p,
                            isDark: isDark,
                            onEdit: widget.onEdit,
                            onArchive: widget.onArchive,
                            onDelete: widget.onDelete,
                          ),
                        ],
                      ),

                      // ── Progress Bar & Percent ──────────────────────
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Progress',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                ),
                              ),
                              Text(
                                '${p.calculatedProgress.toStringAsFixed(0)}%',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: p.calculatedProgress >= 100 ? AppColors.success : AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0.0, end: p.progressFraction),
                              duration: const Duration(milliseconds: 500),
                              curve: Curves.easeOutCubic,
                              builder: (context, value, child) {
                                return LinearProgressIndicator(
                                  value: value,
                                  minHeight: 6,
                                  backgroundColor: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    p.calculatedProgress >= 100 ? AppColors.success : AppColors.primary,
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),

                      // ── Manager & Days Remaining ───────────────────
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Manager Avatar + Name
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 12,
                                backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                                child: Text(
                                  managerInitial,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 130),
                                child: Text(
                                  p.manager.isNotEmpty ? p.manager : 'Unassigned',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),

                          // Days Left / Overdue Chip
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: p.isOverdue
                                  ? AppColors.error.withValues(alpha: 0.1)
                                  : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.shade100),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.calendar,
                                  size: 12,
                                  color: p.isOverdue ? AppColors.error : Colors.grey,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  p.deadlineLabel,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: p.isOverdue ? AppColors.error : (isDark ? Colors.grey.shade300 : Colors.grey.shade700),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      const Divider(height: 1),

                      // ── Budget & Deadline ─────────────────────────
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Budget',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                currencyFmt.format(p.budget),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'Deadline',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                dateFmt.format(p.deadline),
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: p.isOverdue ? AppColors.error : null,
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
    );
  }
}

// =============================================================
// Project Chat Button with Real-time Unread Badge
// =============================================================
class _ProjectChatButton extends ConsumerWidget {
  final ProjectModel project;
  final bool isDark;
  const _ProjectChatButton({required this.project, required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projectId = int.tryParse(project.id) ?? 0;
    final unreadAsync = ref.watch(projectUnreadCountProvider(projectId));
    final unreadCount = unreadAsync.value ?? 0;

    return Tooltip(
      message: 'Project Chat',
      child: InkWell(
        onTap: () => showProjectChatDrawer(context, project),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: unreadCount > 0
                ? AppColors.primary.withValues(alpha: 0.15)
                : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.withValues(alpha: 0.08)),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: unreadCount > 0
                  ? AppColors.primary.withValues(alpha: 0.35)
                  : (isDark ? Colors.white10 : Colors.black12),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.messageSquare,
                size: 15,
                color: unreadCount > 0
                    ? AppColors.primary
                    : (isDark ? Colors.white70 : Colors.black87),
              ),
              if (unreadCount > 0) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$unreadCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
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
}

// =============================================================
// Top-Right 3-Dots Popup Menu
// =============================================================
class _ProjectCardMenu extends StatelessWidget {
  final ProjectModel project;
  final bool isDark;
  final VoidCallback onEdit;
  final VoidCallback onArchive;
  final VoidCallback onDelete;

  const _ProjectCardMenu({
    required this.project,
    required this.isDark,
    required this.onEdit,
    required this.onArchive,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      icon: Icon(
        LucideIcons.moreVertical,
        size: 16,
        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 6,
      color: isDark ? const Color(0xFF1E293B) : Colors.white,
      onSelected: (val) {
        switch (val) {
          case 'view':
            context.push('/admin/projects/${project.id}');
            break;
          case 'edit':
            onEdit();
            break;
          case 'tasks':
            context.push('/admin/projects/${project.id}?tab=tasks');
            break;
          case 'members':
            context.push('/admin/projects/${project.id}?tab=members');
            break;
          case 'archive':
            onArchive();
            break;
          case 'delete':
            onDelete();
            break;
        }
      },
      itemBuilder: (ctx) => [
        _menuItem('view', LucideIcons.eye, 'View Details'),
        _menuItem('edit', LucideIcons.edit2, 'Edit Project'),
        _menuItem('tasks', LucideIcons.checkSquare, 'Manage Tasks'),
        _menuItem('members', LucideIcons.users, 'Team Members'),
        const PopupMenuDivider(height: 1),
        _menuItem(
          'archive',
          project.isArchived ? LucideIcons.archiveRestore : LucideIcons.archive,
          project.isArchived ? 'Unarchive Project' : 'Archive Project',
        ),
        _menuItem('delete', LucideIcons.trash2, 'Delete Project', isDestructive: true),
      ],
    );
  }

  PopupMenuItem<String> _menuItem(
    String value,
    IconData icon,
    String label, {
    bool isDestructive = false,
  }) {
    return PopupMenuItem(
      value: value,
      height: 38,
      child: Row(
        children: [
          Icon(
            icon,
            size: 15,
            color: isDestructive ? AppColors.error : (isDark ? Colors.grey.shade300 : Colors.grey.shade700),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isDestructive ? AppColors.error : null,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================
// Add / Edit Project Dialog (Sectioned)
// =============================================================
class _ProjectAddEditDialog extends StatefulWidget {
  final bool isDark;
  final ProjectModel? existing;
  final List<EmployeeModel> employees;
  final Future<void> Function(ProjectModel p) onSave;

  const _ProjectAddEditDialog({
    required this.isDark,
    this.existing,
    required this.employees,
    required this.onSave,
  });

  @override
  State<_ProjectAddEditDialog> createState() => _ProjectAddEditDialogState();
}

class _ProjectAddEditDialogState extends State<_ProjectAddEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameC;
  late TextEditingController _clientC;
  late TextEditingController _companyC;
  late TextEditingController _budgetC;
  late TextEditingController _descC;

  String? _selectedManagerId;
  String? _selectedManagerName;
  late String _status;
  late String _priority;
  late DateTime _deadline;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _nameC = TextEditingController(text: p?.projectName ?? '');
    _clientC = TextEditingController(text: p?.clientName ?? '');
    _companyC = TextEditingController(text: p?.companyName ?? '');
    _budgetC = TextEditingController(text: p != null ? p.budget.toStringAsFixed(0) : '');
    _descC = TextEditingController(text: p?.description ?? '');

    _selectedManagerId = p?.managerId;
    _selectedManagerName = p?.manager;
    _status = p?.status ?? 'Pending';
    _priority = p?.priority ?? 'Medium';
    _deadline = p?.deadline ?? DateTime.now().add(const Duration(days: 30));
  }

  @override
  void dispose() {
    _nameC.dispose();
    _clientC.dispose();
    _companyC.dispose();
    _budgetC.dispose();
    _descC.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final isEdit = widget.existing != null;
    final dateFmt = DateFormat('dd MMM yyyy');

    return Dialog(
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
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Modal Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        isEdit ? LucideIcons.edit2 : LucideIcons.folderPlus,
                        color: AppColors.primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      isEdit ? 'Edit Project' : 'Create New Project',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 18),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // ── Section 1: Basic Information ──
                _sectionTitle('Basic Information'),
                const SizedBox(height: 10),
                _field(_nameC, 'Project Name *', LucideIcons.folder, isDark, required: true),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _field(_clientC, 'Client Name *', LucideIcons.user, isDark, required: true)),
                    const SizedBox(width: 12),
                    Expanded(child: _field(_companyC, 'Company Name *', LucideIcons.building, isDark, required: true)),
                  ],
                ),
                const SizedBox(height: 20),

                // ── Section 2: Project Management ──
                _sectionTitle('Project Management'),
                const SizedBox(height: 10),

                // Real Employee Manager Dropdown
                Builder(
                  builder: (context) {
                    final uniqueEmployees = <String, EmployeeModel>{};
                    for (final e in widget.employees) {
                      if (e.name.isNotEmpty) uniqueEmployees[e.name] = e;
                    }
                    final managerItems = uniqueEmployees.values.map((e) {
                      return DropdownMenuItem(
                        value: e.name,
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 11,
                              backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                              child: Text(e.name.isNotEmpty ? e.name[0] : '?', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.primary)),
                            ),
                            const SizedBox(width: 8),
                            Text('${e.name} (${e.designation.isNotEmpty ? e.designation : e.role})', style: const TextStyle(fontSize: 13)),
                          ],
                        ),
                      );
                    }).toList();

                    if (_selectedManagerName != null &&
                        _selectedManagerName!.isNotEmpty &&
                        !uniqueEmployees.containsKey(_selectedManagerName)) {
                      managerItems.insert(
                        0,
                        DropdownMenuItem(
                          value: _selectedManagerName,
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 11,
                                backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                                child: Text(_selectedManagerName!.isNotEmpty ? _selectedManagerName![0] : '?', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.primary)),
                              ),
                              const SizedBox(width: 8),
                              Text('$_selectedManagerName (Current)', style: const TextStyle(fontSize: 13)),
                            ],
                          ),
                        ),
                      );
                    }

                    final effectiveValue = (_selectedManagerName != null &&
                            _selectedManagerName!.isNotEmpty &&
                            managerItems.any((item) => item.value == _selectedManagerName))
                        ? _selectedManagerName
                        : (managerItems.isNotEmpty ? managerItems.first.value : null);

                    return DropdownButtonFormField<String>(
                      initialValue: effectiveValue,
                      decoration: InputDecoration(
                        labelText: 'Project Manager *',
                        prefixIcon: const Icon(LucideIcons.userCheck, color: AppColors.primary, size: 18),
                        filled: true,
                        fillColor: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.grey.shade50,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                      items: managerItems,
                      onChanged: (v) {
                        if (v != null) {
                          final emp = uniqueEmployees[v];
                          setState(() {
                            _selectedManagerName = v;
                            if (emp != null) {
                              _selectedManagerId = emp.employeeId.isNotEmpty ? emp.employeeId : emp.id;
                            }
                          });
                        }
                      },
                      validator: (v) => (v == null || v.isEmpty) ? 'Please select a manager' : null,
                    );
                  },
                ),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: _field(
                        _budgetC,
                        'Budget (₹) *',
                        LucideIcons.indianRupee,
                        isDark,
                        keyboardType: TextInputType.number,
                        required: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _deadline,
                            firstDate: DateTime.now().subtract(const Duration(days: 365)),
                            lastDate: DateTime.now().add(const Duration(days: 3650)),
                          );
                          if (picked != null) {
                            setState(() => _deadline = picked);
                          }
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.grey.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.grey.shade300,
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(LucideIcons.calendar, size: 18, color: AppColors.primary),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Deadline *', style: TextStyle(fontSize: 10.5, color: Colors.grey.shade500)),
                                  const SizedBox(height: 2),
                                  Text(dateFmt.format(_deadline), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ],
                          ),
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
                        initialValue: ['Pending', 'Running', 'Done'].contains(_status) ? _status : 'Pending',
                        decoration: InputDecoration(
                          labelText: 'Status',
                          prefixIcon: const Icon(LucideIcons.activity, color: AppColors.primary, size: 18),
                          filled: true,
                          fillColor: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.grey.shade50,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        ),
                        items: ['Pending', 'Running', 'Done'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                        onChanged: (v) => setState(() => _status = v ?? _status),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: ['Low', 'Medium', 'High', 'Urgent'].contains(_priority) ? _priority : 'Medium',
                        decoration: InputDecoration(
                          labelText: 'Priority',
                          prefixIcon: const Icon(LucideIcons.alertCircle, color: AppColors.primary, size: 18),
                          filled: true,
                          fillColor: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.grey.shade50,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        ),
                        items: ['Low', 'Medium', 'High', 'Urgent'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                        onChanged: (v) => setState(() => _priority = v ?? _priority),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // ── Section 3: Description ──
                _sectionTitle('Description'),
                const SizedBox(height: 10),
                _field(_descC, 'Project Description & Objectives', LucideIcons.fileText, isDark, multiLine: true),
                const SizedBox(height: 28),

                // Modal Actions
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _isSaving ? null : _submit,
                        icon: _isSaving
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(LucideIcons.save, size: 18),
                        label: Text(
                          isEdit ? 'Save Changes' : 'Create Project',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final project = ProjectModel(
        id: widget.existing?.id ?? '',
        projectName: _nameC.text.trim(),
        clientName: _clientC.text.trim(),
        companyName: _companyC.text.trim(),
        managerId: _selectedManagerId,
        manager: _selectedManagerName ?? 'Unassigned',
        budget: double.tryParse(_budgetC.text.replaceAll(',', '')) ?? 0.0,
        startDate: widget.existing?.startDate ?? DateTime.now(),
        deadline: _deadline,
        status: _status,
        priority: _priority,
        description: _descC.text.trim(),
        progress: widget.existing?.progress ?? 0.0,
        createdAt: widget.existing?.createdAt ?? DateTime.now(),
      );

      await widget.onSave(project);
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(widget.existing == null ? 'Project created successfully' : 'Project updated successfully'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error, behavior: SnackBarBehavior.floating),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 13,
        color: AppColors.primary,
        letterSpacing: 0.3,
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label,
    IconData icon,
    bool isDark, {
    bool required = false,
    bool multiLine = false,
    TextInputType? keyboardType,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: multiLine ? 3 : 1,
      keyboardType: keyboardType,
      style: const TextStyle(fontSize: 13.5),
      validator: required
          ? (v) => (v == null || v.trim().isEmpty) ? 'Required field' : null
          : null,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AppColors.primary, size: 18),
        filled: true,
        fillColor: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.grey.shade50,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }
}

// =============================================================
// Premium Glass-Style New Project Button =======================
// =============================================================

class _GlassNewProjectButton extends StatefulWidget {
  final VoidCallback onPressed;

  const _GlassNewProjectButton({required this.onPressed});

  @override
  State<_GlassNewProjectButton> createState() => _GlassNewProjectButtonState();
}

class _GlassNewProjectButtonState extends State<_GlassNewProjectButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    const primaryColor = AppColors.primary;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0.0, _isHovered && !_isPressed ? -2.0 : 0.0, 0.0)
            ..scale(_isPressed ? 0.97 : (_isHovered ? 1.02 : 1.0)),
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: primaryColor.withValues(alpha: _isHovered ? 0.18 : 0.10),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: primaryColor.withValues(alpha: _isHovered ? 0.5 : 0.3),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: primaryColor.withValues(alpha: _isHovered ? 0.25 : 0.12),
                blurRadius: _isHovered ? 10 : 6,
                offset: Offset(0, _isHovered ? 4 : 2),
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.plus, size: 18, color: primaryColor),
              SizedBox(width: 8),
              Text(
                'New Project',
                style: TextStyle(
                  color: primaryColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================
// Premium Summary Card (68px Horizontal Layout) ===============
// =============================================================

class _ProjectSummaryCard extends StatefulWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String targetFilter;
  final bool isSelected;
  final bool isInteractive;
  final bool isDark;
  final VoidCallback? onTap;

  const _ProjectSummaryCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.targetFilter,
    required this.isSelected,
    required this.isInteractive,
    required this.isDark,
    this.onTap,
  });

  @override
  State<_ProjectSummaryCard> createState() => _ProjectSummaryCardState();
}

class _ProjectSummaryCardState extends State<_ProjectSummaryCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    final isSelected = widget.isSelected;
    final isDark = widget.isDark;
    final isInteractive = widget.isInteractive;

    return MouseRegion(
      onEnter: (_) {
        if (isInteractive) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (isInteractive) setState(() => _isHovered = false);
      },
      cursor: isInteractive ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: isInteractive ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, _isHovered ? -2 : 0, 0),
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: isSelected
                ? color.withValues(alpha: isDark ? 0.20 : 0.08)
                : (_isHovered
                    ? (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.white)
                    : (isDark ? const Color(0xFF1E293B) : Colors.white)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? color
                  : (_isHovered
                      ? color.withValues(alpha: 0.4)
                      : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0))),
              width: isSelected ? 1.5 : 1.0,
            ),
            boxShadow: [
              if (isSelected)
                BoxShadow(
                  color: color.withValues(alpha: _isHovered ? 0.25 : 0.15),
                  blurRadius: _isHovered ? 12 : 8,
                  offset: Offset(0, _isHovered ? 4 : 2),
                )
              else if (_isHovered)
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                )
              else if (!isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(widget.icon, color: color, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 13,
                    color: isSelected
                        ? (isDark ? Colors.white : color)
                        : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Text(
                  widget.value,
                  key: ValueKey(widget.value),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: isSelected ? color : (isDark ? Colors.white : Colors.black87),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================
// Expandable Total Budget Summary Card =======================
// =============================================================

class _ExpandableTotalBudgetCard extends StatefulWidget {
  final String formattedBudget;
  final bool isDark;

  const _ExpandableTotalBudgetCard({
    required this.formattedBudget,
    required this.isDark,
  });

  @override
  State<_ExpandableTotalBudgetCard> createState() => _ExpandableTotalBudgetCardState();
}

class _ExpandableTotalBudgetCardState extends State<_ExpandableTotalBudgetCard> {
  bool _isExpanded = false;
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF8B5CF6);
    final isDark = widget.isDark;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => _isExpanded = !_isExpanded),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, _isHovered ? -2 : 0, 0),
          decoration: BoxDecoration(
            color: _isHovered
                ? (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.white)
                : (isDark ? const Color(0xFF1E293B) : Colors.white),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _isHovered
                  ? color.withValues(alpha: 0.4)
                  : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
              width: 1.0,
            ),
            boxShadow: [
              if (_isHovered)
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                )
              else if (!isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
            ],
          ),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ─── Header Row ───
                  SizedBox(
                    height: 44,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(LucideIcons.indianRupee, color: color, size: 18),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Total Budget',
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        AnimatedRotation(
                          turns: _isExpanded ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOut,
                          child: Icon(
                            LucideIcons.chevronDown,
                            size: 18,
                            color: isDark ? Colors.white70 : Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isExpanded) ...[
                    const SizedBox(height: 10),
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.grey.shade100,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Total Budget',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.formattedBudget,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
