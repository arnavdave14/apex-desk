import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';
import '../../animations/fade_slide_transition.dart';
import '../../providers/projects_provider.dart';
import '../../models/project_model.dart';
import '../../models/project_status.dart';
import '../../widgets/project/project_chat_drawer.dart';
import '../../providers/project_chat_provider.dart';

class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen>
    with SingleTickerProviderStateMixin {
  String _filterStatus = 'All';
  final _tabs = ['All', 'In Progress', 'Pending', 'Review', 'Completed'];

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _isSearchFocused = false;

  String _searchQuery = '';
  String _sortBy = 'deadline'; // 'deadline', 'created', 'progress', 'priority'
  bool _isGridView = true;

  @override
  void initState() {
    super.initState();
    _searchFocusNode.addListener(() {
      if (mounted) {
        setState(() => _isSearchFocused = _searchFocusNode.hasFocus);
      }
    });
  }

  @override
  void dispose() {
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  int _getTabCount(String tab, List<ProjectModel> projects) {
    switch (tab) {
      case 'In Progress':
        return projects
            .where((p) =>
                p.canonicalStatus == ProjectStatus.inProgress ||
                p.status == 'Running')
            .length;
      case 'Pending':
        return projects
            .where((p) =>
                p.canonicalStatus == ProjectStatus.pending ||
                p.status == 'Pending')
            .length;
      case 'Review':
        return projects
            .where((p) =>
                p.canonicalStatus == ProjectStatus.review ||
                p.status.toLowerCase() == 'review' ||
                p.status.toLowerCase() == 'in review')
            .length;
      case 'Completed':
        return projects
            .where((p) =>
                p.canonicalStatus == ProjectStatus.completed ||
                p.status == 'Done')
            .length;
      default:
        return projects.length;
    }
  }

  String _getSortLabel(String sort) {
    switch (sort) {
      case 'created':
        return 'Recently Created';
      case 'progress':
        return 'Progress';
      case 'priority':
        return 'Priority';
      default:
        return 'Due Date';
    }
  }

  PopupMenuItem<String> _buildSortMenuItem(
    String value,
    String label,
    IconData icon,
    bool isDark,
  ) {
    final isSelected = _sortBy == value;
    return PopupMenuItem<String>(
      value: value,
      height: 40,
      child: Row(
        children: [
          Icon(
            icon,
            size: 14,
            color: isSelected
                ? AppColors.primary
                : (isDark ? Colors.white60 : const Color(0xFF64748B)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                color: isSelected
                    ? AppColors.primary
                    : (isDark ? Colors.white : const Color(0xFF0F172A)),
              ),
            ),
          ),
          if (isSelected)
            const Icon(
              LucideIcons.check,
              size: 14,
              color: AppColors.primary,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final projects = ref.watch(employeeProjectsProvider);

    final totalProjects = projects.length;
    final activeCount = projects
        .where((p) =>
            p.canonicalStatus == ProjectStatus.inProgress ||
            p.status == 'Running')
        .length;

    // Filter by Tab and Search Query
    var filtered = projects.where((p) {
      if (_filterStatus == 'In Progress') {
        if (p.canonicalStatus != ProjectStatus.inProgress &&
            p.status != 'Running') {
          return false;
        }
      } else if (_filterStatus == 'Pending') {
        if (p.canonicalStatus != ProjectStatus.pending &&
            p.status != 'Pending') {
          return false;
        }
      } else if (_filterStatus == 'Review') {
        if (p.canonicalStatus != ProjectStatus.review &&
            p.status.toLowerCase() != 'review' &&
            p.status.toLowerCase() != 'in review') {
          return false;
        }
      } else if (_filterStatus == 'Completed') {
        if (p.canonicalStatus != ProjectStatus.completed &&
            p.status != 'Done') {
          return false;
        }
      }

      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final nameMatch = p.projectName.toLowerCase().contains(query);
        final clientMatch = p.clientName.toLowerCase().contains(query);
        final companyMatch = p.companyName.toLowerCase().contains(query);
        final managerMatch = p.manager.toLowerCase().contains(query);
        final idMatch = p.id.toLowerCase().contains(query) ||
            'prj-${p.id}'.toLowerCase().contains(query);
        if (!nameMatch && !clientMatch && !companyMatch && !managerMatch && !idMatch) {
          return false;
        }
      }
      return true;
    }).toList();

    // Sort Projects
    switch (_sortBy) {
      case 'created':
        filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
      case 'progress':
        filtered
            .sort((a, b) => b.calculatedProgress.compareTo(a.calculatedProgress));
        break;
      case 'priority':
        int score(String prio) {
          switch (prio.toLowerCase()) {
            case 'urgent':
              return 4;
            case 'high':
              return 3;
            case 'medium':
              return 2;
            default:
              return 1;
          }
        }
        filtered.sort((a, b) => score(b.priority).compareTo(score(a.priority)));
        break;
      default: // deadline
        filtered.sort((a, b) => a.deadline.compareTo(b.deadline));
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
          _searchFocusNode.requestFocus();
        },
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () {
          _searchFocusNode.requestFocus();
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_searchFocusNode.hasFocus) {
            _searchFocusNode.unfocus();
          } else if (_searchQuery.isNotEmpty) {
            _searchController.clear();
            setState(() => _searchQuery = '');
          }
        },
      },
      child: Focus(
        autofocus: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header (Title + Clean Dynamic Counter) ──────────────────────
              FadeSlideTransition(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'My Projects',
                          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.5,
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _searchQuery.isNotEmpty || _filterStatus != 'All'
                              ? '$totalProjects Assigned · $activeCount Active · ${filtered.length} showing'
                              : '$totalProjects Assigned · $activeCount Active',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? AppColors.textSecondaryDark
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // ── Clean Consistent Toolbar (Expanded Search on Left) ──────────
              FadeSlideTransition(
                delay: const Duration(milliseconds: 60),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isNarrow = constraints.maxWidth < 780;

                    Widget buildSearchInput({double? width}) {
                      final hasFocus =
                          _isSearchFocused || _searchFocusNode.hasFocus;
                      return Focus(
                        onFocusChange: (focused) {
                          if (_isSearchFocused != focused) {
                            setState(() => _isSearchFocused = focused);
                          }
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          height: 38,
                          width: width,
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF131B2F) : Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: hasFocus
                                  ? (isDark
                                      ? Colors.white70
                                      : const Color(0xFF0F172A))
                                  : (isDark
                                      ? Colors.white12
                                      : const Color(0xFFE2E8F0)),
                              width: 1.0,
                            ),
                            boxShadow: hasFocus
                                ? [
                                    BoxShadow(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.04)
                                          : const Color(0xFF0F172A)
                                              .withValues(alpha: 0.05),
                                      blurRadius: 4,
                                      offset: const Offset(0, 1),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Theme(
                            data: Theme.of(context).copyWith(
                              inputDecorationTheme: const InputDecorationTheme(
                            filled: false,
                            fillColor: Colors.transparent,
                            hoverColor: Colors.transparent,
                            focusColor: Colors.transparent,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                          ),
                        ),
                        child: TextField(
                          controller: _searchController,
                          focusNode: _searchFocusNode,
                          onChanged: (val) =>
                              setState(() => _searchQuery = val.trim()),
                          textAlignVertical: TextAlignVertical.center,
                          cursorColor:
                              isDark ? Colors.white : const Color(0xFF0F172A),
                          cursorWidth: 1.5,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            filled: false,
                            fillColor: Colors.transparent,
                            hoverColor: Colors.transparent,
                            focusColor: Colors.transparent,
                            hintText: 'Search projects...',
                            hintStyle: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? Colors.white38
                                  : const Color(0xFF94A3B8),
                            ),
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 38,
                              minHeight: 38,
                            ),
                            suffixIconConstraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 38,
                            ),
                            prefixIcon: Icon(
                              LucideIcons.search,
                              size: 14,
                              color: hasFocus
                                  ? (isDark
                                      ? Colors.white70
                                      : const Color(0xFF0F172A))
                                  : (isDark
                                      ? Colors.white38
                                      : const Color(0xFF64748B)),
                            ),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? GestureDetector(
                                    onTap: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                    child: Icon(
                                      LucideIcons.x,
                                      size: 13,
                                      color: isDark
                                          ? Colors.white54
                                          : const Color(0xFF64748B),
                                    ),
                                  )
                                : (!hasFocus
                                    ? Padding(
                                        padding: const EdgeInsets.only(right: 8),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 6, vertical: 2.5),
                                              decoration: BoxDecoration(
                                                color: isDark
                                                    ? Colors.white.withValues(alpha: 0.08)
                                                    : const Color(0xFFF1F5F9),
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: isDark
                                                      ? Colors.white12
                                                      : const Color(0xFFE2E8F0),
                                                  width: 1.0,
                                                ),
                                              ),
                                              child: Text(
                                                'Ctrl K',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w600,
                                                  letterSpacing: -0.2,
                                                  color: isDark
                                                      ? Colors.white38
                                                      : const Color(0xFF94A3B8),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    : null),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 0,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }

                // 2. Segmented Capsule Filters with Blue Hover/Active Underline
                final filtersWidget = Container(
                  height: 38,
                  padding: const EdgeInsets.all(3.0),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF131B2F) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                      width: 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: _tabs.map((tab) {
                      final isSelected = _filterStatus == tab;
                      final count = _getTabCount(tab, projects);
                      return _HoverUnderlineTab(
                        tab: tab,
                        count: count,
                        isSelected: isSelected,
                        isDark: isDark,
                        onTap: () => setState(() => _filterStatus = tab),
                      );
                    }).toList(),
                  ),
                );

                // 3. Sort Capsule Dropdown (Opens Directly Underneath + Underline on Hover)
                final sortWidget = PopupMenuButton<String>(
                  position: PopupMenuPosition.under,
                  offset: const Offset(0, 6),
                  tooltip: 'Sort projects',
                  onSelected: (val) => setState(() => _sortBy = val),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                      width: 1.0,
                    ),
                  ),
                  elevation: 8,
                  shadowColor: Colors.black.withValues(alpha: 0.12),
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  itemBuilder: (ctx) => [
                    _buildSortMenuItem(
                        'deadline', 'Due Date (Nearest)', LucideIcons.calendar, isDark),
                    _buildSortMenuItem(
                        'created', 'Recently Created', LucideIcons.clock, isDark),
                    _buildSortMenuItem(
                        'progress', 'Progress %', LucideIcons.trendingUp, isDark),
                    _buildSortMenuItem(
                        'priority', 'Priority (Urgent first)', LucideIcons.flag, isDark),
                  ],
                  child: _HoverUnderlineSortButton(
                    label: _getSortLabel(_sortBy),
                    isDark: isDark,
                  ),
                );

                // 4. View Switcher Capsule (Grid / List)
                final viewSwitcherWidget = Container(
                  height: 38,
                  padding: const EdgeInsets.all(3.0),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF131B2F) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                      width: 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _isGridView = true),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: _isGridView
                                ? (isDark ? const Color(0xFF1E293B) : Colors.white)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: _isGridView
                                ? [
                                    BoxShadow(
                                      color: isDark
                                          ? Colors.black.withValues(alpha: 0.25)
                                          : Colors.black.withValues(alpha: 0.05),
                                      blurRadius: 4,
                                      offset: const Offset(0, 1),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.layoutGrid,
                                size: 13,
                                color: _isGridView
                                    ? (isDark ? Colors.white : const Color(0xFF0F172A))
                                    : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Grid',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: _isGridView ? FontWeight.w600 : FontWeight.normal,
                                  color: _isGridView
                                      ? (isDark ? Colors.white : const Color(0xFF0F172A))
                                      : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => setState(() => _isGridView = false),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: !_isGridView
                                ? (isDark ? const Color(0xFF1E293B) : Colors.white)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: !_isGridView
                                ? [
                                    BoxShadow(
                                      color: isDark
                                          ? Colors.black.withValues(alpha: 0.25)
                                          : Colors.black.withValues(alpha: 0.05),
                                      blurRadius: 4,
                                      offset: const Offset(0, 1),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.list,
                                size: 13,
                                color: !_isGridView
                                    ? (isDark ? Colors.white : const Color(0xFF0F172A))
                                    : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'List',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: !_isGridView ? FontWeight.w600 : FontWeight.normal,
                                  color: !_isGridView
                                      ? (isDark ? Colors.white : const Color(0xFF0F172A))
                                      : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );

                if (isNarrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      buildSearchInput(),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          filtersWidget,
                          sortWidget,
                          viewSwitcherWidget,
                        ],
                      ),
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(
                      child: buildSearchInput(),
                    ),
                    const SizedBox(width: 10),
                    filtersWidget,
                    const SizedBox(width: 10),
                    sortWidget,
                    const SizedBox(width: 8),
                    viewSwitcherWidget,
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          // ── Content Area (Grid or List View with Animated Crossfade) ───
          Expanded(
            child: filtered.isEmpty
                ? _buildEmptyState(isDark)
                : AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    child: _isGridView
                        ? GridView.builder(
                            key: const ValueKey('grid_view'),
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 440,
                              mainAxisExtent: 148,
                              crossAxisSpacing: 14,
                              mainAxisSpacing: 14,
                            ),
                            itemCount: filtered.length,
                            itemBuilder: (ctx, i) => FadeSlideTransition(
                              delay: Duration(milliseconds: i * 40),
                              child: _HoverableProjectCard(
                                project: filtered[i],
                                isDark: isDark,
                                onTap: () => context.push(
                                    '/employee/projects/${filtered[i].id}'),
                              ),
                            ),
                          )
                        : ListView.separated(
                            key: const ValueKey('list_view'),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (ctx, i) => FadeSlideTransition(
                              delay: Duration(milliseconds: i * 30),
                              child: _HoverableProjectListRow(
                                project: filtered[i],
                                isDark: isDark,
                                onTap: () => context.push(
                                    '/employee/projects/${filtered[i].id}'),
                              ),
                            ),
                          ),
                  ),
          ),
        ],
      ),
    ),
  ),
);
  }

  // ── Clean Empty State ───────────────────────────────────────────
  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: FadeSlideTransition(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.03),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _searchQuery.isNotEmpty
                    ? LucideIcons.searchX
                    : LucideIcons.folder,
                size: 36,
                color: isDark ? Colors.white30 : Colors.black26,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              _searchQuery.isNotEmpty
                  ? 'No projects matching "$_searchQuery"'
                  : 'No projects in this category',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : AppColors.textPrimaryLight,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Try adjusting your search or switching filter tabs.',
              style: TextStyle(
                fontSize: 12,
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
            if (_searchQuery.isNotEmpty || _filterStatus != 'All') ...[
              const SizedBox(height: 16),
              GestureDetector(
                onTap: () {
                  _searchController.clear();
                  setState(() {
                    _searchQuery = '';
                    _filterStatus = 'All';
                  });
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white10
                        : Colors.black.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: isDark ? Colors.white12 : Colors.black12),
                  ),
                  child: Text(
                    'Clear Filters',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// =================================================================
// Hover Underline Filter Tab Widget
// =================================================================
class _HoverUnderlineTab extends StatefulWidget {
  final String tab;
  final int count;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const _HoverUnderlineTab({
    required this.tab,
    required this.count,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_HoverUnderlineTab> createState() => _HoverUnderlineTabState();
}

class _HoverUnderlineTabState extends State<_HoverUnderlineTab> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isSelected = widget.isSelected;
    final isDark = widget.isDark;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark ? const Color(0xFF1E293B) : Colors.white)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: isDark
                          ? Colors.black.withValues(alpha: 0.25)
                          : Colors.black.withValues(alpha: 0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${widget.tab} (${widget.count})',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected
                      ? (isDark ? Colors.white : const Color(0xFF0F172A))
                      : (_isHovered
                          ? AppColors.primary
                          : (isDark ? Colors.white54 : const Color(0xFF64748B))),
                ),
              ),
              const SizedBox(height: 2),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                height: 1.8,
                width: isSelected ? 24 : (_isHovered ? 20 : 0),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: isSelected || _isHovered
                      ? [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.35),
                            blurRadius: 3,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =================================================================
// Hover Underline Sort Button Widget (Opens Popup Underneath)
// =================================================================
class _HoverUnderlineSortButton extends StatefulWidget {
  final String label;
  final bool isDark;

  const _HoverUnderlineSortButton({
    required this.label,
    required this.isDark,
  });

  @override
  State<_HoverUnderlineSortButton> createState() =>
      _HoverUnderlineSortButtonState();
}

class _HoverUnderlineSortButtonState extends State<_HoverUnderlineSortButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131B2F) : Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: _isHovered
                ? (isDark ? Colors.white38 : const Color(0xFF94A3B8))
                : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
            width: 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              LucideIcons.arrowUpDown,
              size: 13,
              color: _isHovered
                  ? AppColors.primary
                  : (isDark ? Colors.white60 : const Color(0xFF475569)),
            ),
            const SizedBox(width: 6),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: _isHovered
                        ? (isDark ? Colors.white : AppColors.primary)
                        : (isDark ? Colors.white70 : const Color(0xFF334155)),
                  ),
                ),
                const SizedBox(height: 1),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  height: 1.8,
                  width: _isHovered ? 32 : 0,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(2),
                    boxShadow: _isHovered
                        ? [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.4),
                              blurRadius: 3,
                              offset: const Offset(0, 1),
                            ),
                          ]
                        : null,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 5),
            AnimatedRotation(
              turns: _isHovered ? 0.05 : 0.0,
              duration: const Duration(milliseconds: 160),
              child: Icon(
                LucideIcons.chevronDown,
                size: 12,
                color: _isHovered
                    ? AppColors.primary
                    : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =================================================================
// 1. Compact Hoverable Project Card (Dense Grid View)
// =================================================================
class _HoverableProjectCard extends StatefulWidget {
  final ProjectModel project;
  final bool isDark;
  final VoidCallback onTap;

  const _HoverableProjectCard({
    required this.project,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_HoverableProjectCard> createState() => _HoverableProjectCardState();
}

class _HoverableProjectCardState extends State<_HoverableProjectCard> {
  bool _isHovered = false;

  String _formatCreatedAgo(DateTime createdAt) {
    final diff = DateTime.now().difference(createdAt);
    if (diff.inDays <= 0) return 'Created today';
    if (diff.inDays == 1) return 'Created yesterday';
    if (diff.inDays < 30) return 'Created ${diff.inDays}d ago';
    return 'Created ${DateFormat('d MMM').format(createdAt)}';
  }

  @override
  Widget build(BuildContext context) {
    final proj = widget.project;
    final isDark = widget.isDark;

    Color statusColor;
    if (proj.status == 'Done' ||
        proj.canonicalStatus == ProjectStatus.completed) {
      statusColor = AppColors.success;
    } else if (proj.status == 'Running' ||
        proj.canonicalStatus == ProjectStatus.inProgress) {
      statusColor = AppColors.info;
    } else if (proj.status == 'Review' ||
        proj.canonicalStatus == ProjectStatus.review) {
      statusColor = const Color(0xFF8B5CF6);
    } else {
      statusColor = AppColors.warning;
    }

    final progress = proj.progressFraction;
    final isNewlyCreated =
        DateTime.now().difference(proj.createdAt).inDays <= 2;
    final totalTasks = proj.totalTasks > 0
        ? proj.totalTasks
        : (proj.tasks.isNotEmpty ? proj.tasks.length : 0);

    final clientStr = proj.clientName.trim();
    final compStr = proj.companyName.trim();
    final clientDisplay = clientStr.isNotEmpty
        ? (compStr.isNotEmpty && compStr.toLowerCase() != clientStr.toLowerCase()
            ? '$clientStr ($compStr)'
            : clientStr)
        : (compStr.isNotEmpty ? compStr : 'Internal Project');

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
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
                      ? Colors.white24
                      : Colors.white.withValues(alpha: 0.10))
                  : (_isHovered
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFFE2E8F0)),
              width: 1.2,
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
              // ── Line 1: Title + NEW tag + Status Dot + Chat ─────────────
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
                              : const Color(0xFFCBD5E1),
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
                      proj.projectName,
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
                    proj.status,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _EmployeeProjectChatButton(project: proj, isDark: isDark),
                ],
              ),

              // ── Line 2: Client line + Created Ago ─────────────
              Row(
                children: [
                  Icon(
                    LucideIcons.briefcase,
                    size: 11.5,
                    color: isDark
                        ? Colors.white38
                        : const Color(0xFF94A3B8),
                  ),
                  const SizedBox(width: 4.5),
                  Flexible(
                    child: Text(
                      'Client: $clientDisplay',
                      style: TextStyle(
                        fontSize: 11.5,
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
                    ' · ${_formatCreatedAgo(proj.createdAt)}',
                    style: TextStyle(
                      fontSize: 11,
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

              // ── Line 4: Due Date + Ghost Overdue Pill + Tasks Done ───────
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.calendar,
                        size: 12,
                        color: isDark
                            ? Colors.white38
                            : const Color(0xFF94A3B8),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Due: ${DateFormat('d MMM').format(proj.deadline)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: isDark
                              ? Colors.white70
                              : const Color(0xFF334155),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _buildGhostDeadlinePill(proj, isDark),
                    ],
                  ),
                  Text(
                    totalTasks > 0
                        ? '${proj.completedTasks}/$totalTasks tasks'
                        : 'No tasks yet',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark
                          ? Colors.white38
                          : const Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Ghost Slate Deadline Pill (Rich contrast, zero harsh pink/red) ──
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
                color: Color(0xFFD97706), // Rich warm amber dot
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

// =================================================================
// 2. Compact Hoverable Project List Row (Dense List View)
// =================================================================
class _HoverableProjectListRow extends StatefulWidget {
  final ProjectModel project;
  final bool isDark;
  final VoidCallback onTap;

  const _HoverableProjectListRow({
    required this.project,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_HoverableProjectListRow> createState() =>
      _HoverableProjectListRowState();
}

class _HoverableProjectListRowState extends State<_HoverableProjectListRow> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final proj = widget.project;
    final isDark = widget.isDark;

    Color statusColor;
    if (proj.status == 'Done' ||
        proj.canonicalStatus == ProjectStatus.completed) {
      statusColor = AppColors.success;
    } else if (proj.status == 'Running' ||
        proj.canonicalStatus == ProjectStatus.inProgress) {
      statusColor = AppColors.info;
    } else if (proj.status == 'Review' ||
        proj.canonicalStatus == ProjectStatus.review) {
      statusColor = const Color(0xFF8B5CF6);
    } else {
      statusColor = AppColors.warning;
    }

    final progress = proj.progressFraction;
    final totalTasks = proj.totalTasks > 0
        ? proj.totalTasks
        : (proj.tasks.isNotEmpty ? proj.tasks.length : 0);

    final clientStr = proj.clientName.trim();
    final compStr = proj.companyName.trim();
    final clientDisplay = clientStr.isNotEmpty
        ? (compStr.isNotEmpty && compStr.toLowerCase() != clientStr.toLowerCase()
            ? '$clientStr ($compStr)'
            : clientStr)
        : (compStr.isNotEmpty ? compStr : 'Internal Project');

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isDark
                ? (_isHovered ? const Color(0xFF222F43) : AppColors.cardDark)
                : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark
                  ? (_isHovered
                      ? Colors.white24
                      : Colors.white.withValues(alpha: 0.10))
                  : (_isHovered
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFFE2E8F0)),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? Colors.black.withValues(alpha: _isHovered ? 0.35 : 0.08)
                    : const Color(0xFF0F172A).withValues(
                        alpha: _isHovered ? 0.06 : 0.02),
                blurRadius: _isHovered ? 8 : 2,
                offset: Offset(0, _isHovered ? 2 : 1),
              ),
            ],
          ),
          child: Row(
            children: [
              // Status Indicator Dot
              Container(
                width: 7,
                height: 7,
                decoration:
                    BoxDecoration(color: statusColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 10),

              // Title and Creator
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      proj.projectName,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                        color: isDark
                            ? Colors.white
                            : const Color(0xFF0F172A),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Client: $clientDisplay',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark
                            ? Colors.white38
                            : const Color(0xFF64748B),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),

              // Progress Bar
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 3,
                            backgroundColor: isDark
                                ? Colors.white10
                                : const Color(0xFFF1F5F9),
                            valueColor:
                                AlwaysStoppedAnimation<Color>(statusColor),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${(progress * 100).toInt()}%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: isDark
                              ? Colors.white60
                              : const Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Due Date
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.calendar,
                    size: 12,
                    color: isDark
                        ? Colors.white38
                        : const Color(0xFF94A3B8),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    DateFormat('d MMM yyyy').format(proj.deadline),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark
                          ? Colors.white70
                          : const Color(0xFF334155),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),

              // Tasks Count
              Text(
                totalTasks > 0
                    ? '${proj.completedTasks}/$totalTasks tasks'
                    : 'No tasks',
                style: TextStyle(
                  fontSize: 11,
                  color: isDark
                      ? Colors.white38
                      : const Color(0xFF94A3B8),
                ),
              ),
              const SizedBox(width: 14),

              // Chat Button
              _EmployeeProjectChatButton(project: proj, isDark: isDark),
              const SizedBox(width: 6),

              // Navigate Arrow
              Icon(
                LucideIcons.chevronRight,
                size: 14,
                color: isDark ? Colors.white24 : Colors.black26,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================
// Employee Project Chat Button with Real-time Unread Badge
// =============================================================
class _EmployeeProjectChatButton extends ConsumerWidget {
  final ProjectModel project;
  final bool isDark;
  const _EmployeeProjectChatButton(
      {required this.project, required this.isDark});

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
