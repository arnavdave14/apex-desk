import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_colors.dart';
import '../../models/project_model.dart';
import '../../models/project_status.dart';
import '../../providers/projects_provider.dart';
import '../../providers/employees_provider.dart';
import '../../widgets/project/project_chat_drawer.dart';
import '../../providers/project_chat_provider.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';
import '../../widgets/dialogs/add_edit_project_dialog.dart';
import '../../widgets/common/apex_action_menu.dart';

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
  return ProjectStatus.fromString(status).color;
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
        list = list.where((p) {
          final filterLower = _filterStatus.toLowerCase();
          if (filterLower == 'in progress' || filterLower == 'running') {
            return p.canonicalStatus == ProjectStatus.inProgress;
          }
          if (filterLower == 'completed' || filterLower == 'done') {
            return p.canonicalStatus == ProjectStatus.completed;
          }
          if (filterLower == 'pending') {
            return p.canonicalStatus == ProjectStatus.pending;
          }
          return p.canonicalStatus.displayName.toLowerCase() == filterLower ||
              p.status.toLowerCase() == filterLower;
        }).toList();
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
    final rawProjects = ref.watch(projectsProvider);
    // Strictly isolate real business projects: excludes general chat channels (#...) and direct messages (DM:...)
    final allProjects = rawProjects.where((p) => p.isRealProject).toList();
    final employees = ref.watch(employeesProvider);
    final filtered = _filterAndSort(allProjects);

    // KPI counts (only for active projects)
    final activeProjects = allProjects.where((p) => !p.isArchived).toList();
    final totalCount = activeProjects.length;
    final pendingCount = activeProjects.where((p) => p.canonicalStatus == ProjectStatus.pending).length;
    final inProgressCount = activeProjects.where((p) => p.canonicalStatus == ProjectStatus.inProgress).length;
    final completedCount = activeProjects.where((p) => p.canonicalStatus == ProjectStatus.completed).length;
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
                  _buildKpiRow(context, isDark, totalCount, pendingCount, inProgressCount, completedCount, totalBudget),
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
      ('Total Projects', '$total', const Color(0xFF3B82F6), LucideIcons.folder, 'All', true),
      ('Pending', '$pending', const Color(0xFFF59E0B), LucideIcons.clock, 'Pending', true),
      ('In Progress', '$running', const Color(0xFF3B82F6), LucideIcons.playCircle, 'In Progress', true),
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
                final isSelected = _filterStatus == targetFilter;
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
                final isSelected = _filterStatus == targetFilter;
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
    return SliverGrid(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 440,
        mainAxisExtent: 148,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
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
          color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
          width: 1.0,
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
                              p.canonicalStatus.displayName,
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
    showAddEditProjectDialog(context);
  }

  void _showEditProjectDialog(BuildContext context, bool isDark, ProjectModel project, List<EmployeeModel> employees) {
    showAddEditProjectDialog(context, existing: project);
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
                ? (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0))
                : Colors.transparent,
            width: 1.0,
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
                      color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
                      width: 1.0,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide(
                      color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
                      width: 1.0,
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
                color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
                width: 1.0,
              ),
            ),
            child: PopupMenuButton<String>(
              position: PopupMenuPosition.under,
              offset: const Offset(0, 6),
              elevation: 8,
              constraints: const BoxConstraints(minWidth: 180),
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: apexPopupMenuShape(isDark),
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
                    padding: EdgeInsets.zero,
                    child: ApexMenuHoverTile(
                      label: s,
                      isDark: isDark,
                      isSelected: isSelected,
                      trailing: isSelected
                          ? const Icon(LucideIcons.check, size: 14, color: AppColors.primary)
                          : null,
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
                color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
                width: 1.0,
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

  String _formatCreatedAgo(DateTime createdAt) {
    final diff = DateTime.now().difference(createdAt);
    if (diff.inDays <= 0) return 'Created today';
    if (diff.inDays == 1) return 'Created yesterday';
    if (diff.inDays < 30) return 'Created ${diff.inDays}d ago';
    return 'Created ${DateFormat('d MMM').format(createdAt)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    final isDark = widget.isDark;

    Color statusColor;
    if (p.status == 'Done' ||
        p.canonicalStatus == ProjectStatus.completed) {
      statusColor = AppColors.success;
    } else if (p.status == 'Running' ||
        p.canonicalStatus == ProjectStatus.inProgress) {
      statusColor = AppColors.info;
    } else if (p.status == 'Review' ||
        p.canonicalStatus == ProjectStatus.review) {
      statusColor = const Color(0xFF8B5CF6);
    } else {
      statusColor = AppColors.warning;
    }

    final progress = p.progressFraction;
    final isNewlyCreated =
        DateTime.now().difference(p.createdAt).inDays <= 2;
    final totalTasks = p.totalTasks > 0
        ? p.totalTasks
        : (p.tasks.isNotEmpty ? p.tasks.length : 0);

    final currencyFmt = NumberFormat.currency(symbol: '₹', decimalDigits: 0, locale: 'en_IN');

    // Subtitle logic: Clean manager / client resolution
    final clientStr = p.clientName.trim();
    final compStr = p.companyName.trim();
    final clientDisplay = clientStr.isNotEmpty
        ? (compStr.isNotEmpty && compStr.toLowerCase() != clientStr.toLowerCase()
            ? '$clientStr ($compStr)'
            : clientStr)
        : (compStr.isNotEmpty ? compStr : '');

    final hasRealManager = p.manager.trim().isNotEmpty &&
        p.manager.trim().toLowerCase() != 'unassigned';
    final pmMember = !hasRealManager
        ? p.members.where((m) =>
            m.role.toLowerCase().contains('manager') ||
            m.role.toLowerCase() == 'project manager' ||
            m.role.toLowerCase().contains('lead')).firstOrNull
        : null;
    String subTitle;
    if (hasRealManager) {
      subTitle = 'Manager: ${p.manager.trim()}';
    } else if (pmMember != null &&
        pmMember.employeeName.trim().isNotEmpty &&
        pmMember.employeeName.trim().toLowerCase() != 'unassigned') {
      final roleStr = pmMember.role.trim().isNotEmpty ? ' (${pmMember.role.trim()})' : '';
      subTitle = 'Manager: ${pmMember.employeeName.trim()}$roleStr';
    } else if (clientDisplay.isNotEmpty) {
      subTitle = 'Client: $clientDisplay';
    } else {
      subTitle = 'Internal Project';
    }

    return FadeTransition(
      opacity: _fadeAnim,
      child: SlideTransition(
        position: _slideAnim,
        child: MouseRegion(
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => context.push('/admin/projects/${p.id}'),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(0, _isHovered ? -2.5 : 0.0, 0),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                color: isDark
                    ? (_isHovered ? const Color(0xFF222F43) : AppColors.cardDark)
                    : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark
                      ? (_isHovered
                          ? Colors.white.withValues(alpha: 0.18)
                          : Colors.white.withValues(alpha: 0.08))
                      : (_isHovered
                          ? AppColors.primary.withValues(alpha: 0.35)
                          : const Color(0xFFE2E8F0)),
                  width: 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isDark
                        ? Colors.black.withValues(alpha: _isHovered ? 0.45 : 0.15)
                        : const Color(0xFF0F172A).withValues(
                            alpha: _isHovered ? 0.08 : 0.035),
                    blurRadius: _isHovered ? 14 : 5,
                    offset: Offset(0, _isHovered ? 4 : 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // ── Line 1: Title + NEW tag + Status Dot + Chat + Menu ─────
                  Row(
                    children: [
                      if (isNewlyCreated) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1.5),
                          margin: const EdgeInsets.only(right: 6),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white12
                                : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white24
                                  : const Color(0xFFE2E8F0),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            'NEW',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white70
                                  : const Color(0xFF334155),
                            ),
                          ),
                        ),
                      ],
                      Expanded(
                        child: Text(
                          p.projectName,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14.5,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                            letterSpacing: -0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Micro Status Dot & Text
                      Container(
                        width: 6,
                        height: 6,
                        decoration:
                            BoxDecoration(color: statusColor, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        p.status,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : const Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _ProjectChatButton(project: p, isDark: isDark),
                      const SizedBox(width: 4),
                      _ProjectCardMenu(
                        project: p,
                        isDark: isDark,
                        onEdit: widget.onEdit,
                        onArchive: widget.onArchive,
                        onDelete: widget.onDelete,
                      ),
                    ],
                  ),

                  // ── Line 2: Subtitle line + Created Ago ─────────────
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(
                        LucideIcons.briefcase,
                        size: 12,
                        color: isDark
                            ? Colors.white38
                            : const Color(0xFF94A3B8),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          subTitle,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.15,
                            leadingDistribution: TextLeadingDistribution.even,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? Colors.white60
                                : const Color(0xFF475569),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        ' · ${_formatCreatedAgo(p.createdAt)}',
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.15,
                          leadingDistribution: TextLeadingDistribution.even,
                          color: isDark
                              ? Colors.white38
                              : const Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                  ),

                  // ── Line 3: Thin 3px Progress Bar ───────────────────────────
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Progress',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: isDark
                                  ? Colors.white38
                                  : const Color(0xFF64748B),
                            ),
                          ),
                          Text(
                            progress > 0
                                ? '${(progress * 100).toInt()}%'
                                : '0% · Not started',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? Colors.white70
                                  : (progress > 0
                                      ? const Color(0xFF0F172A)
                                      : const Color(0xFF94A3B8)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: progress),
                          duration: const Duration(milliseconds: 500),
                          curve: Curves.easeOutCubic,
                          builder: (context, val, _) => LinearProgressIndicator(
                            value: val,
                            minHeight: 3,
                            backgroundColor: isDark
                                ? Colors.white10
                                : const Color(0xFFF1F5F9),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              progress > 0 ? statusColor : Colors.transparent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  // ── Line 4: Due Date + Ghost Overdue Pill + Budget/Tasks ───────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Icon(
                            LucideIcons.calendar,
                            size: 12,
                            color: isDark
                                ? Colors.white38
                                : const Color(0xFF94A3B8),
                          ),
                          const SizedBox(width: 4.5),
                          Text(
                            'Due: ${DateFormat('d MMM').format(p.deadline)}',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.15,
                              leadingDistribution: TextLeadingDistribution.even,
                              fontWeight: FontWeight.w500,
                              color: isDark
                                  ? Colors.white70
                                  : const Color(0xFF334155),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _buildGhostDeadlinePill(p, isDark),
                        ],
                      ),
                      Text(
                        p.budget > 0
                            ? currencyFmt.format(p.budget)
                            : (totalTasks > 0
                                ? '${p.completedTasks}/$totalTasks tasks'
                                : 'No tasks yet'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: p.budget > 0 ? FontWeight.w700 : FontWeight.w400,
                          color: isDark
                              ? (p.budget > 0 ? Colors.white70 : Colors.white38)
                              : (p.budget > 0 ? const Color(0xFF0F172A) : const Color(0xFF94A3B8)),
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
    );
  }

  // ── Ghost Slate Deadline Pill ──
  Widget _buildGhostDeadlinePill(ProjectModel project, bool isDark) {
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
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark
                ? const Color(0xFF10B981).withValues(alpha: 0.35)
                : const Color(0xFFA7F3D0),
            width: 0.8,
          ),
        ),
        child: Text(
          'Completed',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
          ),
        ),
      );
    }

    final days = project.daysRemaining;
    final isOverdue = project.isOverdue;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: isOverdue
            ? (isDark
                ? const Color(0xFF451A03).withValues(alpha: 0.35)
                : const Color(0xFFFEF3C7))
            : (isDark
                ? Colors.white.withValues(alpha: 0.06)
                : const Color(0xFFF1F5F9)),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isOverdue
              ? (isDark
                  ? const Color(0xFFF59E0B).withValues(alpha: 0.4)
                  : const Color(0xFFFDE68A))
              : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isOverdue) ...[
            Container(
              width: 5,
              height: 5,
              decoration: const BoxDecoration(
                color: Color(0xFFD97706),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4.5),
          ],
          Text(
            isOverdue
                ? '${days.abs()}d overdue'
                : (days == 0
                    ? 'Due today'
                    : (days == 1 ? 'Due tomorrow' : '$days days left')),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: isOverdue
                  ? (isDark
                      ? const Color(0xFFFDE68A)
                      : const Color(0xFFB45309))
                  : (isDark
                      ? Colors.white70
                      : const Color(0xFF475569)),
            ),
          ),
        ],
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
    final projectId = project.numericId;
    final unreadAsync = ref.watch(projectUnreadCountProvider(projectId));
    final unreadCount = unreadAsync.value ?? 0;

    return Tooltip(
      message: 'Project Chat',
      child: InkWell(
        onTap: () => showProjectChatDrawer(context, project, ref: ref),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            color: unreadCount > 0
                ? AppColors.primary.withValues(alpha: 0.15)
                : (isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : const Color(0xFFF1F5F9)),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: unreadCount > 0
                  ? AppColors.primary.withValues(alpha: 0.35)
                  : (isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.messageSquare,
                size: 13.5,
                color: unreadCount > 0
                    ? AppColors.primary
                    : (isDark ? Colors.white70 : const Color(0xFF475569)),
              ),
              if (unreadCount > 0) ...[
                const SizedBox(width: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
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
    final List<ApexMenuItem<String>> items = [
      const ApexMenuItem(value: 'view', icon: LucideIcons.eye, label: 'View Details'),
      const ApexMenuItem(value: 'edit', icon: LucideIcons.edit2, label: 'Edit Project'),
      const ApexMenuItem(value: 'tasks', icon: LucideIcons.checkSquare, label: 'Manage Tasks'),
      const ApexMenuItem(value: 'members', icon: LucideIcons.users, label: 'Team Members'),
      const ApexMenuItem(value: 'delete', icon: LucideIcons.trash2, label: 'Delete Project', isDestructive: true),
    ];

    return ApexActionMenu<String>(
      items: items,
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
          case 'delete':
            onDelete();
            break;
        }
      },
      child: Padding(
        padding: const EdgeInsets.all(4.0),
        child: Icon(
          LucideIcons.moreVertical,
          size: 16,
          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
        ),
      ),
    );
  }
}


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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? Colors.white70 : const Color(0xFF475569);
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);

    return MouseRegion(
      onEnter: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _isHovered = true); }); },
      onExit: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _isHovered = false); }); },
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
            ..scaleByDouble(
              _isPressed ? 0.97 : (_isHovered ? 1.02 : 1.0),
              _isPressed ? 0.97 : (_isHovered ? 1.02 : 1.0),
              1.0,
              1.0,
            ),
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: borderColor,
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.plus, size: 18, color: textColor),
              const SizedBox(width: 8),
              Text(
                'New Project',
                style: TextStyle(
                  color: textColor,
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
        if (isInteractive && mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (isInteractive && mounted) setState(() => _isHovered = false);
      },
      cursor: isInteractive ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: isInteractive ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, _isHovered ? -1 : 0, 0),
          height: 38,
          decoration: BoxDecoration(
            color: isSelected
                ? color.withValues(alpha: isDark ? 0.12 : 0.04)
                : (isDark ? const Color(0xFF1E293B) : Colors.white),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSelected
                  ? color.withValues(alpha: isDark ? 0.55 : 0.38)
                  : (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)),
              width: 1.0,
            ),
            boxShadow: [
              if (isSelected)
                BoxShadow(
                  color: color.withValues(alpha: 0.05),
                  blurRadius: 5,
                  offset: const Offset(0, 1),
                )
              else if (!isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(widget.icon, color: color, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Text(
                          widget.label,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.15,
                            leadingDistribution: TextLeadingDistribution.even,
                            color: isSelected
                                ? (isDark ? Colors.white : color)
                                : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: -4.5,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween<double>(
                              begin: 0.0,
                              end: (_isHovered || isSelected) ? 1.0 : 0.0,
                            ),
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            builder: (context, factor, _) => FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: factor,
                              child: Container(
                                height: 1.5,
                                decoration: BoxDecoration(
                                  color: isSelected ? color.withValues(alpha: 0.85) : const Color(0xFF3B82F6),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    widget.value,
                    key: ValueKey(widget.value),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      height: 1.15,
                      leadingDistribution: TextLeadingDistribution.even,
                      color: isSelected ? color : (isDark ? Colors.white : Colors.black87),
                    ),
                  ),
                ),
              ],
            ),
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
      onEnter: (_) {
        if (mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (mounted) setState(() => _isHovered = false);
      },
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => _isExpanded = !_isExpanded),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, _isHovered && !_isExpanded ? -1 : 0, 0),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(_isExpanded ? 16 : 999),
            border: Border.all(
              color: _isExpanded
                  ? color.withValues(alpha: isDark ? 0.55 : 0.38)
                  : (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)),
              width: 1.0,
            ),
            boxShadow: [
              if (_isExpanded)
                BoxShadow(
                  color: isDark ? Colors.black.withValues(alpha: 0.15) : color.withValues(alpha: 0.05),
                  blurRadius: 6,
                  offset: const Offset(0, 1.5),
                )
              else if (!isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
            ],
          ),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 14,
                vertical: _isExpanded ? 10 : 0,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ─── Header Row ───
                  SizedBox(
                    height: 38,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Icon(LucideIcons.indianRupee, color: color, size: 16),
                        const SizedBox(width: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Text(
                                'Total Budget',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.15,
                                  leadingDistribution: TextLeadingDistribution.even,
                                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: -4.5,
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween<double>(
                                    begin: 0.0,
                                    end: (_isHovered || _isExpanded) ? 1.0 : 0.0,
                                  ),
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, factor, _) => FractionallySizedBox(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: factor,
                                    child: Container(
                                      height: 1.5,
                                      decoration: BoxDecoration(
                                        color: _isExpanded ? color.withValues(alpha: 0.85) : const Color(0xFF3B82F6),
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        AnimatedRotation(
                          turns: _isExpanded ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          child: Icon(
                            LucideIcons.chevronDown,
                            size: 16,
                            color: isDark ? Colors.white70 : Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isExpanded) ...[
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.grey.shade100,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Total Budget',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.formattedBudget,
                      style: const TextStyle(
                        fontSize: 18,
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
