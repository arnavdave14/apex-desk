import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../providers/projects_provider.dart';
import '../../models/project_model.dart';
import '../../theme/app_motion.dart';
import '../dashboard/desktop_scroll_propagator.dart';
import '../dashboard/premium_content_card.dart';
import '../common/apex_action_menu.dart';

/// Employee Project Analysis Widget
/// Displays employee-authorized projects filtered by status (All, Running, Pending, Completed)
/// via a compact 3-dot popup menu, presenting identical project-level progress
/// and status metrics as Admin, direct project detail routing on tap,
/// and bottom "View All Projects →" navigation.
class EmployeeMyProjectsWidget extends ConsumerStatefulWidget {
  const EmployeeMyProjectsWidget({super.key});

  @override
  ConsumerState<EmployeeMyProjectsWidget> createState() =>
      _EmployeeMyProjectsWidgetState();
}

class _EmployeeMyProjectsWidgetState
    extends ConsumerState<EmployeeMyProjectsWidget> {
  final _scrollController = ScrollController();
  String _selectedFilter = 'All';

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  List<ProjectModel> _applyFilter(List<ProjectModel> projects, String filter) {
    switch (filter) {
      case 'Running':
        const runningStatuses = {'running', 'in progress', 'planning'};
        return projects
            .where((p) =>
                !p.isArchived &&
                runningStatuses.contains(p.status.trim().toLowerCase()))
            .toList();
      case 'Pending':
        return projects
            .where((p) =>
                !p.isArchived &&
                p.status.trim().toLowerCase() == 'pending')
            .toList();
      case 'Completed':
        const completedStatuses = {'done', 'completed'};
        return projects
            .where((p) =>
                !p.isArchived &&
                completedStatuses.contains(p.status.trim().toLowerCase()))
            .toList();
      case 'All':
      default:
        return projects.where((p) => !p.isArchived).toList();
    }
  }

  String _getEmptyMessage(String filter) {
    switch (filter) {
      case 'Running':
        return "No running projects assigned to you.";
      case 'Pending':
        return "No pending projects assigned to you.";
      case 'Completed':
        return "No completed projects assigned to you.";
      case 'All':
      default:
        return "No assigned projects.";
    }
  }

  Widget _buildFilterMenu(BuildContext context, bool isDark) {
    const options = ['All', 'Running', 'Pending', 'Completed'];

    return Theme(
      data: Theme.of(context).copyWith(
        hoverColor: Colors.transparent,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
      ),
      child: PopupMenuButton<String>(
        tooltip: '',
        padding: EdgeInsets.zero,
        position: PopupMenuPosition.under,
        offset: const Offset(0, 6),
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        elevation: 6,
        shadowColor: Colors.black.withValues(alpha: 0.2),
        shape: apexPopupMenuShape(isDark),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Icon(
              LucideIcons.moreVertical,
              size: 16,
              color: isDark ? Colors.white70 : const Color(0xFF64748B),
            ),
          ),
        ),
        onSelected: (val) {
          setState(() => _selectedFilter = val);
        },
        itemBuilder: (context) {
          return options.map((opt) {
            final isSelected = _selectedFilter == opt;
            return PopupMenuItem<String>(
              value: opt,
              height: 36,
              padding: EdgeInsets.zero,
              child: _ProjectFilterMenuItem(
                label: opt,
                isSelected: isSelected,
                isDark: isDark,
                onTap: () {
                  Navigator.pop(context, opt);
                },
              ),
            );
          }).toList();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final myProjects = ref.watch(employeeProjectsProvider);

    final displayedProjects = _applyFilter(myProjects, _selectedFilter);

    return Container(
      width: double.infinity,
      height: 340,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.05),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header: Project Analysis + Count Badge + 3-Dot Filter ───
          PremiumCardHeader(
            icon: const Icon(
              LucideIcons.briefcase,
              color: Color(0xFF8B5CF6),
              size: 18,
            ),
            title: "My Projects",
            iconBackgroundColor: const Color(
              0xFF8B5CF6,
            ).withValues(alpha: 0.15),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF8B5CF6).withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.20),
                    ),
                  ),
                  child: Text(
                    _selectedFilter == 'All'
                        ? 'Total Projects: ${displayedProjects.length}'
                        : '$_selectedFilter Projects: ${displayedProjects.length}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF8B5CF6),
                    ),
                  ),
                ),
                _buildFilterMenu(context, isDark),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── Project List ─────────────────────────────────────────────
          Expanded(
            child: displayedProjects.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.briefcase,
                          size: 32,
                          color: isDark ? Colors.white24 : Colors.black26,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _getEmptyMessage(_selectedFilter),
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? Colors.white54 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  )
                : DesktopScrollPropagator(
                    childController: _scrollController,
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context)
                          .copyWith(scrollbars: false),
                      child: RawScrollbar(
                        controller: _scrollController,
                        thumbColor: isDark ? Colors.white24 : Colors.black26,
                        radius: const Radius.circular(4),
                        thickness: 4,
                        child: ListView.separated(
                          controller: _scrollController,
                          physics: const ClampingScrollPhysics(),
                          itemCount: displayedProjects.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final project = displayedProjects[index];
                            return _EmployeeProjectCardRow(
                              project: project,
                              isDark: isDark,
                            );
                          },
                        ),
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 8),

          // ── Bottom: View All Projects → ─────────────────────────────
          Center(
            child: TextButton(
              onPressed: () => context.push('/employee/projects'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF8B5CF6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text("View All"),
                  SizedBox(width: 4),
                  Icon(LucideIcons.arrowRight, size: 14),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectFilterMenuItem extends StatefulWidget {
  final String label;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const _ProjectFilterMenuItem({
    required this.label,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_ProjectFilterMenuItem> createState() => _ProjectFilterMenuItemState();
}

class _ProjectFilterMenuItemState extends State<_ProjectFilterMenuItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    const activeColor = Color(0xFF8B5CF6);
    final inactiveColor =
        widget.isDark ? Colors.white70 : const Color(0xFF475569);
    final isHighlighted = widget.isSelected || _isHovered;
    final textColor = isHighlighted
        ? (widget.isSelected
            ? activeColor
            : (widget.isDark ? Colors.white : const Color(0xFF1E293B)))
        : inactiveColor;
    final isUnderlined = widget.isSelected || _isHovered;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (mounted && !_isHovered) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (mounted && _isHovered) setState(() => _isHovered = false);
      },
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(6),
        hoverColor: activeColor.withValues(alpha: 0.05),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight:
                      widget.isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 3),
              SizedBox(
                height: 2,
                child: TweenAnimationBuilder<double>(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  tween: Tween<double>(
                    begin: 0.0,
                    end: isUnderlined ? 1.0 : 0.0,
                  ),
                  builder: (context, factor, _) {
                    if (factor <= 0.0) return const SizedBox.shrink();
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: factor.clamp(0.0, 1.0),
                        child: Container(
                          decoration: BoxDecoration(
                            color: activeColor,
                            borderRadius: BorderRadius.circular(1),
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

class _EmployeeProjectCardRow extends StatefulWidget {
  final ProjectModel project;
  final bool isDark;

  const _EmployeeProjectCardRow({
    required this.project,
    required this.isDark,
  });

  @override
  State<_EmployeeProjectCardRow> createState() =>
      _EmployeeProjectCardRowState();
}

class _EmployeeProjectCardRowState extends State<_EmployeeProjectCardRow> {
  bool _isHovered = false;

  Color _getStatusColor(String status) {
    final s = status.trim().toLowerCase();
    if (s == 'completed' || s == 'done') return const Color(0xFF10B981);
    if (s == 'in progress' || s == 'running') return const Color(0xFF8B5CF6);
    if (s == 'planning') return const Color(0xFFF59E0B);
    return const Color(0xFF64748B);
  }

  Widget _buildTaskStats(ProjectModel project, bool isDark) {
    final String label;
    if (project.totalTasks > 0) {
      label =
          '${project.completedTasks}/${project.totalTasks} Tasks • ${(project.progressFraction * 100).toInt()}%';
    } else {
      label = '${(project.progressFraction * 100).toInt()}% Done';
    }

    return Text(
      label,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: isDark ? Colors.white60 : const Color(0xFF64748B),
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildDeadlineBadge(ProjectModel project, bool isDark) {
    final Color color;
    final IconData icon;
    final String text;

    if (project.isOverdue) {
      color = const Color(0xFFEF4444);
      icon = LucideIcons.alertCircle;
      text = 'Overdue · ${DateFormat('MMM dd').format(project.deadline)}';
    } else if (project.daysRemaining == 0) {
      color = const Color(0xFFF59E0B);
      icon = LucideIcons.clock;
      text = 'Due Today';
    } else if (project.daysRemaining == 1) {
      color = const Color(0xFFF59E0B);
      icon = LucideIcons.calendar;
      text = 'Due Tomorrow';
    } else {
      color = isDark ? Colors.white54 : const Color(0xFF64748B);
      icon = LucideIcons.calendar;
      text = 'Due ${DateFormat('MMM dd').format(project.deadline)}';
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            fontSize: 11,
            fontWeight: project.isOverdue || project.daysRemaining <= 1
                ? FontWeight.w600
                : FontWeight.normal,
            color: color,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    final isDark = widget.isDark;
    final statusColor = _getStatusColor(p.status);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!_isHovered && mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered && mounted) setState(() => _isHovered = false);
      },
      child: GestureDetector(
        onTap: () {
          try {
            context.push('/employee/projects/${p.id}');
          } catch (_) {}
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: isDark
                ? (_isHovered
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.white.withValues(alpha: 0.02))
                : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _isHovered
                  ? const Color(0xFF8B5CF6).withValues(alpha: 0.35)
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : const Color(0xFFE2E8F0)),
              width: 1.0,
            ),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.08),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : [],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      p.projectName,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : const Color(0xFF1E293B),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(
                        alpha: _isHovered ? 0.16 : 0.1,
                      ),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: statusColor.withValues(
                          alpha: _isHovered ? 0.35 : 0.18,
                        ),
                      ),
                    ),
                    child: Text(
                      p.status,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedSlide(
                    duration: const Duration(milliseconds: 180),
                    offset: Offset(_isHovered ? 0.2 : 0.0, 0),
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 180),
                      opacity: _isHovered ? 1.0 : 0.35,
                      child: const Icon(
                        LucideIcons.arrowRight,
                        size: 14,
                        color: Color(0xFF8B5CF6),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: p.progressFraction),
                  duration: AppMotion.progress,
                  curve: AppMotion.easeOut,
                  builder: (context, value, _) {
                    return LinearProgressIndicator(
                      value: value,
                      minHeight: 5,
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : const Color(0xFFE2E8F0),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        _isHovered
                            ? const Color(0xFF8B5CF6)
                            : const Color(0xFF8B5CF6).withValues(alpha: 0.85),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: _buildTaskStats(p, isDark)),
                  const SizedBox(width: 8),
                  _buildDeadlineBadge(p, isDark),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
