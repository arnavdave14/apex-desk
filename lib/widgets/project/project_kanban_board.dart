import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../models/project_task_model.dart';
import '../../theme/app_colors.dart';
import '../../utils/workspace_utils.dart';
import '../common/apex_action_menu.dart';
import 'project_task_inspector_drawer.dart';
import 'task_daily_update_dialog.dart';

class ProjectKanbanBoard extends StatefulWidget {
  final String projectId;
  final List<ProjectTask> tasks;
  final bool isAdmin;
  final bool isProjectManager;
  final String? currentEmployeeName;
  final String? currentEmployeeId;
  final bool allowAllTasksDrag;
  final VoidCallback? onAddTask;
  final Function(String taskId, String newStatus, {String? notes}) onTaskStatusChanged;
  final void Function(ProjectTask task)? onEditTask;
  final Function(String taskId)? onDeleteTask;

  const ProjectKanbanBoard({
    super.key,
    required this.projectId,
    required this.tasks,
    required this.isAdmin,
    this.isProjectManager = false,
    this.currentEmployeeName,
    this.currentEmployeeId,
    this.allowAllTasksDrag = false,
    this.onAddTask,
    required this.onTaskStatusChanged,
    this.onEditTask,
    this.onDeleteTask,
  });

  @override
  State<ProjectKanbanBoard> createState() => _ProjectKanbanBoardState();
}

class _ProjectKanbanBoardState extends State<ProjectKanbanBoard> {
  final bool _isListView = false;
  String _searchQuery = '';
  final String _selectedPriority = 'All';
  String _selectedAssignee = 'All';
  String _selectedMonth = 'All';

  final List<String> _kanbanColumns = [
    'Pending',
    'In Progress',
    'Review',
    'Rework',
    'Completed',
  ];

  final Map<String, ScrollController> _columnScrollControllers = {};
  int? _lastHandledScrollMicros;

  ScrollController _getColScrollController(String colName) {
    return _columnScrollControllers.putIfAbsent(colName, () => ScrollController());
  }

  @override
  void dispose() {
    for (final c in _columnScrollControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Filter tasks
    final filteredTasks = widget.tasks.where((task) {
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final taskKey = _getTaskKey(task).toLowerCase();
        final matchesTitle = task.title.toLowerCase().contains(q);
        final matchesDesc = task.description.toLowerCase().contains(q);
        final matchesAssignee = (task.assignedEmployeeName ?? task.assignedTo).toLowerCase().contains(q);
        final matchesKey = taskKey.contains(q);
        if (!matchesTitle && !matchesDesc && !matchesAssignee && !matchesKey) return false;
      }

      if (_selectedPriority != 'All') {
        if (task.priority.toLowerCase() != _selectedPriority.toLowerCase()) return false;
      }

      if (_selectedAssignee != 'All') {
        final assignee = task.assignedEmployeeName ?? task.assignedTo;
        if (assignee != _selectedAssignee) return false;
      }

      if (_selectedMonth != 'All') {
        bool matches = false;
        if (task.dueDate != null && DateFormat('MMMM yyyy').format(task.dueDate!) == _selectedMonth) {
          matches = true;
        }
        if (DateFormat('MMMM yyyy').format(task.createdAt) == _selectedMonth) {
          matches = true;
        }
        if (!matches) return false;
      }

      return true;
    }).toList();

    // Unique assignees for filter
    final assignees = <String>{'All'};
    for (final t in widget.tasks) {
      final name = t.assignedEmployeeName ?? t.assignedTo;
      if (name.isNotEmpty) assignees.add(name);
    }

    // Unique months for filter: include current month and past 11 months (last 12 months)
    final monthSet = <String>{};
    final now = DateTime.now();
    for (int i = 0; i < 12; i++) {
      final mDate = DateTime(now.year, now.month - i, 1);
      monthSet.add(DateFormat('MMMM yyyy').format(mDate));
    }

    // Also include any future or past task months that exist
    for (final t in widget.tasks) {
      if (t.dueDate != null) {
        monthSet.add(DateFormat('MMMM yyyy').format(t.dueDate!));
      }
      monthSet.add(DateFormat('MMMM yyyy').format(t.createdAt));
    }

    final sortedMonths = monthSet.toList();
    sortedMonths.sort((a, b) {
      try {
        final dateA = DateFormat('MMMM yyyy').parse(a);
        final dateB = DateFormat('MMMM yyyy').parse(b);
        return dateB.compareTo(dateA); // Newest first
      } catch (_) {
        return 0;
      }
    });
    final months = ['All', ...sortedMonths];

    // Compute task counts per month
    final monthCounts = <String, int>{'All': widget.tasks.length};
    for (final m in sortedMonths) {
      monthCounts[m] = widget.tasks.where((t) {
        if (t.dueDate != null && DateFormat('MMMM yyyy').format(t.dueDate!) == m) return true;
        return DateFormat('MMMM yyyy').format(t.createdAt) == m;
      }).length;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final hasBoundedHeight = constraints.hasBoundedHeight;

        Widget content;
        if (_isListView) {
          content = filteredTasks.isEmpty
              ? _buildEmptyState(isDark)
              : _buildListView(context, isDark, filteredTasks);
        } else {
          final screenHeight = MediaQuery.sizeOf(context).height;
          final dynamicHeight = (screenHeight - 270).clamp(640.0, 1200.0);
          content = _buildKanbanBoard(
            context,
            isDark,
            filteredTasks,
            height: hasBoundedHeight ? null : dynamicHeight,
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: hasBoundedHeight ? MainAxisSize.max : MainAxisSize.min,
          children: [
            // ─── Filter & Toolbar Row ─────────────────────────────
            _buildFilterToolbar(isDark, assignees.toList(), months, monthCounts),
            const SizedBox(height: 16),

            // ─── Main Content (Kanban or List) ────────────────────
            if (hasBoundedHeight && !_isListView)
              Expanded(child: content)
            else
              content,
          ],
        );
      },
    );
  }

  // ─── Filter & Toolbar ───────────────────────────────────────
  Widget _buildFilterToolbar(
    bool isDark,
    List<String> assignees,
    List<String> months,
    Map<String, int> monthCounts,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          // Search Input
          Expanded(
            child: SizedBox(
              height: 40,
              child: TextField(
                onChanged: (val) => setState(() => _searchQuery = val.trim()),
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Search tasks...',
                  hintStyle: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? Colors.white38 : Colors.grey.shade500,
                  ),
                  prefixIcon: const Icon(LucideIcons.search, size: 16, color: Colors.grey),
                  filled: true,
                  fillColor: isDark ? AppColors.cardDark : Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: BorderSide(color: isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: BorderSide(color: isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: BorderSide(color: isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 0),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Month Filter Dropdown (Option 1 with downward popup & blue animated underline)
          _AnimatedMonthFilterDropdown(
            isDark: isDark,
            selectedMonth: _selectedMonth,
            months: months,
            monthCounts: monthCounts,
            onSelected: (val) {
              setState(() => _selectedMonth = val);
            },
          ),
          const SizedBox(width: 10),



          // Assignee Filter (if multiple assignees exist)
          if (assignees.length > 1) ...[
            Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: isDark ? AppColors.cardDark : Colors.white,
                borderRadius: BorderRadius.circular(30),
                border: Border.all(
                  color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                ),
              ),
              child: TooltipVisibility(
                visible: false,
                child: Theme(
                  data: Theme.of(context).copyWith(
                    hoverColor: Colors.transparent,
                    splashColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                  ),
                  child: PopupMenuButton<String>(
                    tooltip: '',
                  borderRadius: BorderRadius.circular(30),
                  initialValue: _selectedAssignee,
                  position: PopupMenuPosition.under,
                  offset: const Offset(0, 6),
                  shape: apexPopupMenuShape(isDark),
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _selectedAssignee == 'All' ? 'All Assignees' : _selectedAssignee,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(width: 6),
                    const Icon(LucideIcons.chevronDown, size: 14),
                  ],
                ),
                itemBuilder: (context) => assignees.map((a) {
                  final isSel = _selectedAssignee == a;
                  final text = a == 'All' ? 'All Assignees' : a;
                  return PopupMenuItem(
                    value: a,
                    padding: EdgeInsets.zero,
                    child: ApexMenuHoverTile(
                      label: text,
                      isDark: isDark,
                      isSelected: isSel,
                      trailing: isSel
                          ? const Icon(LucideIcons.check, size: 14, color: AppColors.primary)
                          : null,
                    ),
                  );
                }).toList(),
                onSelected: (val) {
                  setState(() => _selectedAssignee = val);
                },
              ),
            ),
          ),
        ),
          const SizedBox(width: 10),
          ],

          // Add Task Button
          if (widget.onAddTask != null) ...[
            ElevatedButton.icon(
              onPressed: widget.onAddTask,
              icon: Icon(
                LucideIcons.plus,
                size: 14,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
              label: Text(
                'Add Task',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark ? AppColors.cardDark : Colors.white,
                foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
                minimumSize: const Size(0, 38),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                  side: BorderSide(
                    color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }


  // ─── 5-Column Drag-and-Drop Kanban Board ────────────────────
  Widget _buildKanbanBoard(BuildContext context, bool isDark, List<ProjectTask> tasks, {double? height}) {
    final board = LayoutBuilder(
      builder: (context, constraints) {
        final minColWidth = 220.0;
        final totalMinNeeded = (minColWidth * 5) + (14 * 5); // 5 columns + margins
        final isScrollable = constraints.maxWidth < totalMinNeeded;
        
        final dynamicColWidth = (constraints.maxWidth - (14 * 5)) / 5;
        final finalColWidth = isScrollable ? minColWidth : dynamicColWidth;

        final boardContent = Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _kanbanColumns.map((colName) {
            final colTasks = tasks.where((t) => _matchesColumn(t.status, colName)).toList();
            return _buildKanbanColumnTarget(context, isDark, colName, colTasks, finalColWidth);
          }).toList(),
        );

        final boardWidget = isScrollable
            ? SingleChildScrollView(
                primary: false,
                scrollDirection: Axis.horizontal,
                child: boardContent,
              )
            : boardContent;

        return Listener(
          onPointerSignal: (pointerSignal) {
            if (pointerSignal is PointerScrollEvent) {
              if (_lastHandledScrollMicros == pointerSignal.timeStamp.inMicroseconds) return;
              final dy = pointerSignal.scrollDelta.dy;
              if (dy == 0) return;
              final parentScrollable = Scrollable.maybeOf(context);
              if (parentScrollable != null) {
                parentScrollable.position.pointerScroll(dy);
              }
            }
          },
          child: boardWidget,
        );
      },
    );

    if (height != null) {
      return SizedBox(height: height, child: board);
    }
    return board;
  }

  Widget _buildKanbanColumnTarget(
    BuildContext context,
    bool isDark,
    String colName,
    List<ProjectTask> colTasks,
    double colWidth,
  ) {
    final accentColor = _columnColor(colName);

    return DragTarget<ProjectTask>(
      onWillAcceptWithDetails: (details) {
        final draggedTask = details.data;
        if (!_canUserModifyTask(draggedTask)) return false;
        // Don't accept if already in this column
        if (_matchesColumn(draggedTask.status, colName)) return false;
        return true;
      },
      onAcceptWithDetails: (details) {
        final draggedTask = details.data;
        if (!_canUserModifyTask(draggedTask)) return;
        _handleDrop(context, draggedTask, colName);
      },
      builder: (context, candidateData, rejectedData) {
        final isHovered = candidateData.isNotEmpty;

        return Listener(
          onPointerSignal: (pointerSignal) {
            if (pointerSignal is PointerScrollEvent) {
              final dy = pointerSignal.scrollDelta.dy;
              if (dy == 0) return;

              _lastHandledScrollMicros = pointerSignal.timeStamp.inMicroseconds;

              final colCtrl = _getColScrollController(colName);
              if (colCtrl.hasClients) {
                final pos = colCtrl.position;
                final canScrollDown = dy > 0 && pos.pixels < pos.maxScrollExtent;
                final canScrollUp = dy < 0 && pos.pixels > pos.minScrollExtent;

                if (canScrollDown || canScrollUp) {
                  pos.pointerScroll(dy);
                  return;
                }
              }

              // Propagate vertical pointer scroll to parent page Scrollable
              final parentScrollable = Scrollable.maybeOf(context);
              if (parentScrollable != null) {
                parentScrollable.position.pointerScroll(dy);
              }
            }
          },
          child: Container(
            width: colWidth,
            margin: const EdgeInsets.only(right: 14),
            child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isHovered
                ? accentColor.withValues(alpha: isDark ? 0.15 : 0.08)
                : (isDark ? AppColors.cardDark.withValues(alpha: 0.6) : const Color(0xFFF8FAFC)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isHovered
                  ? accentColor
                  : (isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
              width: isHovered ? 2 : 1,
            ),
            boxShadow: isHovered
                ? [
                    BoxShadow(
                      color: accentColor.withValues(alpha: 0.2),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Column Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: accentColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            colName,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      "${colTasks.length}",
                      style: TextStyle(
                        color: accentColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Task Cards List
              Expanded(
                child: colTasks.isEmpty
                    ? Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                          decoration: BoxDecoration(
                            color: isHovered
                                ? accentColor.withValues(alpha: isDark ? 0.12 : 0.06)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isHovered
                                  ? accentColor.withValues(alpha: 0.5)
                                  : (isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
                              width: 1.2,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isHovered) ...[
                                Icon(LucideIcons.arrowDownCircle, size: 14, color: accentColor),
                                const SizedBox(width: 6),
                              ],
                              Text(
                                isHovered ? 'Drop task here' : 'No tasks',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isHovered ? FontWeight.w600 : FontWeight.normal,
                                  color: isHovered
                                      ? accentColor
                                      : (isDark ? Colors.white24 : Colors.grey.shade400),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _buildGroupedColumnTaskList(context, colTasks, isDark, colName, accentColor),
              ),
            ],
          ),
        ),
      ),
    );
  },
    );
  }

  bool _canUserModifyTask(ProjectTask task) {
    if (widget.isAdmin) return true;
    if (widget.allowAllTasksDrag) return true;
    final empName = widget.currentEmployeeName?.trim().toLowerCase() ?? '';
    final empId = widget.currentEmployeeId?.trim().toLowerCase() ?? '';
    if (empName.isEmpty && empId.isEmpty) return false;
    final assignedTo = task.assignedTo.trim().toLowerCase();
    final assignedEmpName = task.assignedEmployeeName?.trim().toLowerCase() ?? '';

    // 1. Match by Employee ID
    if (empId.isNotEmpty && (assignedTo == empId || assignedEmpName == empId)) {
      return true;
    }

    // 2. Match by Employee Name (exact match or token match e.g. 'pratham' in 'pratham jain')
    if (empName.isNotEmpty) {
      if (assignedTo == empName || assignedEmpName == empName) {
        return true;
      }
      final empTokens = empName.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
      if (assignedEmpName.isNotEmpty && empTokens.contains(assignedEmpName)) {
        return true;
      }
      if (assignedTo.isNotEmpty && empTokens.contains(assignedTo)) {
        return true;
      }
    }

    return false;
  }

  // ─── Draggable Task Card ────────────────────────────────────
  Widget _buildDraggableTaskCard(
    BuildContext context,
    ProjectTask task,
    bool isDark,
    String currentColName,
  ) {
    final cardWidget = _buildTaskCardContent(context, task, isDark, currentColName);

    // Read-only for unauthorized users/tasks
    if (!_canUserModifyTask(task)) {
      return cardWidget;
    }

    return Draggable<ProjectTask>(
      data: task,
      feedback: Material(
        color: Colors.transparent,
        child: Transform.rotate(
          angle: 0.04,
          child: SizedBox(
            width: 280,
            child: Container(
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: cardWidget,
            ),
          ),
        ),
      ),
      childWhenDragging: Opacity(
        opacity: 0.35,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.grey.shade400,
              style: BorderStyle.solid,
            ),
          ),
          child: cardWidget,
        ),
      ),
      child: cardWidget,
    );
  }

  String _getTaskKey(ProjectTask task) {
    // 1. Check if title starts with [CODE] or (CODE) or CODE:
    final match = RegExp(r'^\[([A-Za-z0-9_\-#]+)\]\s*').firstMatch(task.title);
    if (match != null) return match.group(1)!;
    final prefixMatch = RegExp(r'^([A-Za-z0-9_\-]+-\d+):\s*').firstMatch(task.title);
    if (prefixMatch != null) return prefixMatch.group(1)!;

    // 2. Sequential project number based on createdAt order in this project
    final sorted = List<ProjectTask>.from(widget.tasks)
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final index = sorted.indexWhere((t) => t.id == task.id);
    if (index != -1) {
      return 'TASK-${index + 1}';
    }

    return 'TASK-${task.id}';
  }

  String _getCleanTitle(ProjectTask task) {
    final match = RegExp(r'^\[([A-Za-z0-9_\-#]+)\]\s*').firstMatch(task.title);
    if (match != null) return task.title.substring(match.end).trim();
    final prefixMatch = RegExp(r'^([A-Za-z0-9_\-]+-\d+):\s*').firstMatch(task.title);
    if (prefixMatch != null) return task.title.substring(prefixMatch.end).trim();
    return task.title;
  }

  // ─── Task Card UI ───────────────────────────────────────────
  Widget _buildTaskCardContent(
    BuildContext context,
    ProjectTask task,
    bool isDark,
    String currentColName,
  ) {
    final priorityClr = _priorityColor(task.priority);
    final assigneeName = task.assignedEmployeeName ?? task.assignedTo;
    final taskKey = _getTaskKey(task);
    final cleanTitle = _getCleanTitle(task);

    final String issueType;
    final IconData issueIcon;
    final Color issueColor;
    final lowerTitle = cleanTitle.toLowerCase();
    if (lowerTitle.contains('bug') || lowerTitle.contains('fix') || lowerTitle.contains('error')) {
      issueType = 'Bug';
      issueIcon = LucideIcons.bug;
      issueColor = AppColors.error;
    } else if (lowerTitle.contains('feat') || lowerTitle.contains('add')) {
      issueType = 'Feature';
      issueIcon = LucideIcons.zap;
      issueColor = const Color(0xFF8B5CF6);
    } else if (lowerTitle.contains('story') || lowerTitle.contains('user')) {
      issueType = 'Story';
      issueIcon = LucideIcons.bookOpen;
      issueColor = const Color(0xFF10B981);
    } else {
      issueType = 'Task';
      issueIcon = LucideIcons.checkSquare;
      issueColor = AppColors.primary;
    }

    return _HoverableTaskCard(
      onTap: () => _showTaskDetailsDialog(context, task, isDark),
      accentColor: _columnColor(currentColName),
      priorityColor: priorityClr,
      isDark: isDark,
      isRework: currentColName == 'Rework',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Jira Issue Key & Type Row
          Row(
            children: [
              Tooltip(
                message: issueType,
                child: Icon(issueIcon, size: 11, color: issueColor),
              ),
              const SizedBox(width: 4),
              Text(
                taskKey,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.3,
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                ),
              ),
              const Spacer(),
              if ((widget.onEditTask != null || widget.onDeleteTask != null) &&
                  (widget.isAdmin || widget.isProjectManager)) ...[
                ApexActionMenu<String>(
                  items: [
                    if (widget.onEditTask != null)
                      const ApexMenuItem(
                        value: 'edit',
                        icon: LucideIcons.pencil,
                        label: 'Edit Task',
                      ),
                    if (widget.onDeleteTask != null)
                      const ApexMenuItem(
                        value: 'delete',
                        icon: LucideIcons.trash2,
                        label: 'Delete Task',
                        isDestructive: true,
                      ),
                  ],
                  onSelected: (val) {
                    if (val == 'edit' && widget.onEditTask != null) {
                      widget.onEditTask!(task);
                    } else if (val == 'delete' && widget.onDeleteTask != null) {
                      _confirmDeleteTask(context, task, isDark);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.all(4.0),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(LucideIcons.moreVertical, size: 14, color: Colors.grey),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 5),

          // Title
          Text(
            cleanTitle,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13.5,
              height: 1.25,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),

          if ((task.status == 'Rework' || task.status == 'Rejected') &&
              task.rejectionReason != null &&
              task.rejectionReason!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.3)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(LucideIcons.alertTriangle, size: 12, color: Color(0xFFD97706)),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      'Rework Note: ${task.rejectionReason}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFFD97706),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (task.status == 'Review' &&
              task.githubLink != null &&
              task.githubLink!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.fileCheck2, size: 12, color: AppColors.primary),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      'Submission: ${task.githubLink}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.primary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),

          // Badges: Priority + Assignee + Due Date
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [


              // Assignee Chip
              if (assigneeName.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white10 : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 7,
                        backgroundColor: AppColors.primary.withValues(alpha: 0.2),
                        child: Text(
                          assigneeName[0].toUpperCase(),
                          style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: AppColors.primary),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        assigneeName,
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),

              // Duration & Daily Updates Chip (Employee + Admin Monitor)
              if (int.tryParse(task.id) != null)
                InkWell(
                  onTap: () {
                    final tid = int.tryParse(task.id);
                    if (tid == null) return;
                    TaskDailyUpdateDialog.show(
                      context,
                      taskId: tid,
                      taskTitle: cleanTitle,
                      initialStatus: task.status,
                      initialProgress: task.progressPercent,
                      daysTaken: task.daysTaken,
                      startedAt: task.startedAt,
                      completedAt: task.completedAt,
                      canPostUpdate: _canUserModifyTask(task) || widget.isAdmin,
                    );
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.clipboardCheck, size: 11, color: AppColors.primary),
                        const SizedBox(width: 4),
                        Text(
                          task.daysTaken > 0
                              ? '${task.daysTaken}d • ${task.progressPercent}% • Updates (${task.updatesCount})'
                              : (task.updatesCount > 0
                                  ? 'Updates (${task.updatesCount})'
                                  : 'Daily Update'),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Read-only indicator for non-editable tasks
              if (!_canUserModifyTask(task))
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white10 : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.lock,
                        size: 9.5,
                        color: isDark ? Colors.white54 : const Color(0xFF64748B),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'Read-only',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.white54 : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),

              // Due Date
              if (task.dueDate != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: (task.dueDate!.isBefore(DateTime.now()) && task.status != 'Completed') 
                        ? AppColors.error.withValues(alpha: 0.1) 
                        : (isDark ? Colors.white10 : const Color(0xFFF1F5F9)),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.calendar, 
                        size: 10, 
                        color: (task.dueDate!.isBefore(DateTime.now()) && task.status != 'Completed') 
                            ? AppColors.error 
                            : (isDark ? Colors.white54 : Colors.grey.shade600)
                      ),
                      const SizedBox(width: 4),
                      Text(
                        DateFormat('d MMM').format(task.dueDate!),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: (task.dueDate!.isBefore(DateTime.now()) && task.status != 'Completed') ? FontWeight.bold : FontWeight.w500,
                          color: (task.dueDate!.isBefore(DateTime.now()) && task.status != 'Completed') 
                              ? AppColors.error 
                              : (isDark ? Colors.white54 : Colors.grey.shade700),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),

          // Quick Action Footer
          if (task.status != 'Approved' && task.status != 'Completed') ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (task.status == 'Pending')
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => widget.onTaskStatusChanged(task.id, 'In Progress'),
                      icon: Icon(
                        LucideIcons.play,
                        size: 11.5,
                        color: isDark ? AppColors.primaryLight : AppColors.primary,
                      ),
                      label: Text(
                        'Start Task',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark ? AppColors.primaryLight : AppColors.primary,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary.withValues(alpha: isDark ? 0.18 : 0.08),
                        foregroundColor: isDark ? AppColors.primaryLight : AppColors.primary,
                        elevation: 0,
                        shadowColor: Colors.transparent,
                        side: BorderSide(
                          color: AppColors.primary.withValues(alpha: isDark ? 0.35 : 0.2),
                          width: 0.8,
                        ),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                      ),
                    ),
                  ),
                if (task.status == 'In Progress' || task.status == 'Rework' || task.status == 'Rejected')
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _showSubmitModal(context, task),
                      icon: Icon(
                        LucideIcons.send,
                        size: 11.5,
                        color: isDark ? AppColors.primaryLight : AppColors.primary,
                      ),
                      label: Text(
                        'Submit Review',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark ? AppColors.primaryLight : AppColors.primary,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary.withValues(alpha: isDark ? 0.18 : 0.08),
                        foregroundColor: isDark ? AppColors.primaryLight : AppColors.primary,
                        elevation: 0,
                        shadowColor: Colors.transparent,
                        side: BorderSide(
                          color: AppColors.primary.withValues(alpha: isDark ? 0.35 : 0.2),
                          width: 0.8,
                        ),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                      ),
                    ),
                  ),
                if (task.status == 'Ready for Review' || task.status == 'Review') ...[
                  if (widget.isAdmin || widget.isProjectManager) ...[
                    // Admin & Project Manager can directly Approve or send to Rework
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => widget.onTaskStatusChanged(task.id, 'Completed'),
                              icon: const Icon(LucideIcons.check, size: 12),
                              label: const Text('Approve', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.success.withValues(alpha: isDark ? 0.22 : 0.12),
                                foregroundColor: isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
                                elevation: 0,
                                shadowColor: Colors.transparent,
                                side: BorderSide(
                                  color: AppColors.success.withValues(alpha: isDark ? 0.4 : 0.25),
                                  width: 0.8,
                                ),
                                padding: const EdgeInsets.symmetric(vertical: 5.5),
                                minimumSize: Size.zero,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _showReworkFeedbackDialog(context, task),
                              icon: const Icon(LucideIcons.rotateCcw, size: 11),
                              label: const Text('Rework', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.18 : 0.08),
                                foregroundColor: const Color(0xFFD97706),
                                side: BorderSide(
                                  color: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.4 : 0.25),
                                  width: 0.8,
                                ),
                                padding: const EdgeInsets.symmetric(vertical: 5.5),
                                minimumSize: Size.zero,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: isDark ? 0.12 : 0.05),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: isDark ? 0.22 : 0.12),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(LucideIcons.clock, size: 11, color: isDark ? AppColors.primaryLight : AppColors.primary),
                            const SizedBox(width: 5),
                            Text(
                              'Under Review...',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: isDark ? AppColors.primaryLight : AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ─── List View Option ───────────────────────────────────────
  Widget _buildListView(BuildContext context, bool isDark, List<ProjectTask> tasks) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: tasks.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final task = tasks[index];
        return _buildTaskCardContent(context, task, isDark, task.status);
      },
    );
  }

  // ─── Empty State ────────────────────────────────────────────
  Widget _buildEmptyState(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                LucideIcons.checkSquare,
                size: 32,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              "No Tasks Found",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.isAdmin
                  ? 'Click "+ Add Task" to assign work to team members.'
                  : 'No tasks currently match your filter.',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  // ─── Drag & Drop Drop Handler ───────────────────────────────
  void _handleDrop(BuildContext context, ProjectTask task, String targetColumn) {
    // Determine the standard new status string
    String newStatus;
    switch (targetColumn) {
      case 'Pending':
        newStatus = 'Pending';
        break;
      case 'In Progress':
        newStatus = 'In Progress';
        break;
      case 'Review':
        newStatus = 'Review';
        break;
      case 'Rework':
        newStatus = 'Rework';
        break;
      case 'Completed':
        newStatus = 'Completed';
        break;
      default:
        newStatus = targetColumn;
    }

    // Role check: If normal employee (neither admin nor project manager) is dragging to Review, show submit notes dialog
    if (!widget.isAdmin && !widget.isProjectManager && (newStatus == 'Review' || newStatus == 'Ready for Review')) {
      _showSubmitModal(context, task);
      return;
    }

    // Role check: If non-admin and non-manager employee tries to move directly to Completed
    if (!widget.isAdmin && !widget.isProjectManager && newStatus == 'Completed') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tasks must be submitted for Admin / Manager Review before marking as Completed.'),
          backgroundColor: AppColors.warning,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Fire status change
    widget.onTaskStatusChanged(task.id, newStatus);
  }

  void _showTaskDetailsDialog(BuildContext context, ProjectTask task, bool isDark) {
    showTaskInspectorDrawer(
      context: context,
      task: task,
      taskKey: _getTaskKey(task),
      isDark: isDark,
      isAdmin: widget.isAdmin,
      currentEmployeeName: widget.currentEmployeeName,
      onTaskStatusChanged: widget.onTaskStatusChanged,
      onEditTask: widget.onEditTask != null ? () => widget.onEditTask!(task) : null,
      onDeleteTask: widget.onDeleteTask != null ? () => _confirmDeleteTask(context, task, isDark) : null,
      onApproveTask: () => widget.onTaskStatusChanged(task.id, 'Completed'),
      onShowReworkModal: (t) => _showReworkModal(context, t),
      onShowSubmitModal: (t) => _showSubmitModal(context, t),
    );
  }

  void _confirmDeleteTask(BuildContext context, ProjectTask task, bool isDark) {
    showWorkspaceDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(LucideIcons.trash2, color: AppColors.error, size: 20),
            SizedBox(width: 10),
            Text('Delete Task', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          'Are you sure you want to delete "${_getCleanTitle(task)}"? This action cannot be undone.',
          style: TextStyle(
            fontSize: 13,
            color: isDark ? Colors.white70 : const Color(0xFF475569),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: isDark ? Colors.white60 : const Color(0xFF64748B),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              widget.onDeleteTask?.call(task.id);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Delete', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showReworkModal(BuildContext context, ProjectTask task) {
    final reasonCtrl = TextEditingController();
    showWorkspaceDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(LucideIcons.alertCircle, color: Color(0xFFF59E0B), size: 18),
            SizedBox(width: 10),
            Text('Request Rework', style: TextStyle(fontSize: 16)),
          ],
        ),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Task: ${task.title}',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: reasonCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Rework Instructions / Feedback *',
                  hintText: 'Explain what needs to be changed or fixed...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  contentPadding: const EdgeInsets.all(12),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              widget.onTaskStatusChanged(task.id, 'Rework', notes: reasonCtrl.text.trim());
              Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF59E0B),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Send for Rework'),
          ),
        ],
      ),
    );
  }

  void _showSubmitModal(BuildContext context, ProjectTask task) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final linkCtrl = TextEditingController(text: task.githubLink);
    showWorkspaceDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(LucideIcons.send, color: AppColors.primary, size: 18),
            SizedBox(width: 10),
            Text('Submit Task for Review', style: TextStyle(fontSize: 16)),
          ],
        ),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Task: ${task.title}',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: linkCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Work Notes / PR Link (Optional)',
                  hintText: 'Enter PR link or completed notes...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  contentPadding: const EdgeInsets.all(12),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              widget.onTaskStatusChanged(task.id, 'Review', notes: linkCtrl.text.trim());
              Navigator.pop(ctx);
            },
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
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
              elevation: 0,
            ),
            child: Text(
              'Submit',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isDark ? AppColors.primaryLight : AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Helpers ────────────────────────────────────────────────
  bool _matchesColumn(String status, String colName) {
    final s = status.toLowerCase().replaceAll('_', ' ').replaceAll('-', ' ').trim();
    final isDone = s == 'completed' || s == 'done' || s == 'approved' || s == 'finished';
    final isReview = s == 'review' || s == 'in review' || s == 'under review' || s == 'ready for review';
    final isRework = s == 'rework' || s == 'rejected' || s == 'changes requested' || s == 'needs rework' || s == 'blocked';
    final isInProgress = s == 'in progress' || s == 'running' || s == 'doing' || s == 'started' || s == 'active';
    final isPending = s == 'pending' || s == 'onhold' || s == 'on hold' || s == 'todo' || s == 'to do' || s == 'open';

    switch (colName) {
      case 'In Progress':
        return isInProgress;
      case 'Review':
        return isReview;
      case 'Rework':
        return isRework;
      case 'Completed':
        return isDone;
      case 'Pending':
        return isPending || (!isInProgress && !isReview && !isRework && !isDone);
      default:
        return false;
    }
  }

  // ─── Grouped Task List by Assignee (Your Tasks Top + Team Tasks by Member) ───
  Widget _buildGroupedColumnTaskList(
    BuildContext context,
    List<ProjectTask> colTasks,
    bool isDark,
    String colName,
    Color accentColor,
  ) {
    if (widget.isAdmin) {
      return ListView.separated(
        controller: _getColScrollController(colName),
        primary: false,
        physics: const ClampingScrollPhysics(),
        itemCount: colTasks.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final task = colTasks[index];
          return _buildDraggableTaskCard(context, task, isDark, colName);
        },
      );
    }

    final myTasks = colTasks.where((t) => _canUserModifyTask(t)).toList();
    final teamTasks = colTasks.where((t) => !_canUserModifyTask(t)).toList();

    // Group team tasks by assignee
    final Map<String, List<ProjectTask>> groupedTeam = {};
    for (final t in teamTasks) {
      final name = (t.assignedEmployeeName != null && t.assignedEmployeeName!.trim().isNotEmpty)
          ? t.assignedEmployeeName!.trim()
          : (t.assignedTo.trim().isNotEmpty ? t.assignedTo.trim() : 'Unassigned');
      groupedTeam.putIfAbsent(name, () => []).add(t);
    }

    final sortedAssignees = groupedTeam.keys.toList()
      ..sort((a, b) => groupedTeam[b]!.length.compareTo(groupedTeam[a]!.length));

    return ListView(
      controller: _getColScrollController(colName),
      primary: false,
      physics: const ClampingScrollPhysics(),
      children: [
        if (myTasks.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            margin: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                const Icon(LucideIcons.star, size: 12, color: AppColors.primary),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'YOUR TASKS (${myTasks.length})',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                      color: AppColors.primary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          for (final t in myTasks)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildDraggableTaskCard(context, t, isDark, colName),
            ),
        ],
        if (teamTasks.isNotEmpty) ...[
          if (myTasks.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Divider(
                color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                height: 1,
              ),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            margin: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Icon(
                  LucideIcons.users,
                  size: 12,
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'TEAM TASKS (${teamTasks.length})',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          for (final assignee in sortedAssignees) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              margin: const EdgeInsets.only(top: 4, bottom: 6),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 6.5,
                    backgroundColor: isDark ? Colors.white12 : Colors.grey.shade300,
                    child: Text(
                      assignee.isNotEmpty ? assignee[0].toUpperCase() : '?',
                      style: TextStyle(
                        fontSize: 7.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      '$assignee (${groupedTeam[assignee]!.length})',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            for (final t in groupedTeam[assignee]!)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _buildDraggableTaskCard(context, t, isDark, colName),
              ),
          ],
        ],
      ],
    );
  }

  void _showReworkFeedbackDialog(BuildContext context, ProjectTask task) {
    final reasonC = TextEditingController();
    showWorkspaceDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(LucideIcons.rotateCcw, size: 18, color: Color(0xFFF59E0B)),
            ),
            const SizedBox(width: 10),
            const Text('Send Task for Rework', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Task: ${_getCleanTitle(task)} (${_getTaskKey(task)})',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonC,
                maxLines: 3,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  labelText: 'Rework Feedback / What needs fixing? *',
                  hintText: 'e.g. Header mobile responsive nahi hai, padding theek karo...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF59E0B),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              final reason = reasonC.text.trim();
              Navigator.pop(ctx);
              widget.onTaskStatusChanged(
                task.id,
                'Rework',
                notes: reason.isNotEmpty ? reason : 'Rework requested by manager',
              );
            },
            child: const Text('Send to Rework'),
          ),
        ],
      ),
    );
  }

  Color _columnColor(String colName) {
    switch (colName) {
      case 'Pending':
        return AppColors.warning;
      case 'In Progress':
        return AppColors.info;
      case 'Review':
        return AppColors.primary;
      case 'Rework':
        return const Color(0xFFF59E0B);
      case 'Completed':
        return AppColors.success;
      default:
        return Colors.grey;
    }
  }


  Color _priorityColor(String priority) {
    switch (priority) {
      case 'High':
      case 'Urgent':
        return AppColors.error;
      case 'Medium':
        return AppColors.warning;
      default:
        return AppColors.info;
    }
  }
}

// ─── Interactive Hoverable Task Card ─────────────────────────────
class _HoverableTaskCard extends StatefulWidget {
  final VoidCallback onTap;
  final Color accentColor;
  final Color? priorityColor;
  final bool isDark;
  final bool isRework;
  final Widget child;

  const _HoverableTaskCard({
    required this.onTap,
    required this.accentColor,
    this.priorityColor,
    required this.isDark,
    required this.isRework,
    required this.child,
  });

  @override
  State<_HoverableTaskCard> createState() => _HoverableTaskCardState();
}

class _HoverableTaskCardState extends State<_HoverableTaskCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final borderColor = widget.isRework
        ? const Color(0xFFF59E0B).withValues(alpha: _isHovered ? 0.8 : 0.4)
        : (_isHovered
            ? AppColors.primary.withValues(alpha: widget.isDark ? 0.45 : 0.35)
            : (widget.isDark ? Colors.white10 : const Color(0xFFE2E8F0)));

    final shadowColor = _isHovered
        ? (widget.isRework
            ? const Color(0xFFF59E0B).withValues(alpha: widget.isDark ? 0.28 : 0.15)
            : AppColors.primary.withValues(alpha: widget.isDark ? 0.22 : 0.08))
        : (widget.isDark
            ? Colors.black.withValues(alpha: 0.25)
            : Colors.black.withValues(alpha: 0.04));

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, _isHovered ? -3.0 : 0.0, 0),
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: shadowColor,
                blurRadius: _isHovered ? 16 : 6,
                offset: Offset(0, _isHovered ? 5 : 2),
              ),
            ],
          ),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: borderColor,
                width: _isHovered ? 1.2 : 1.0,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Padding(
                padding: const EdgeInsets.all(13),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A modern Month Filter Dropdown featuring:
/// - Downward opening popup underneath trigger (`PopupMenuPosition.under`)
/// - Circular / smooth rounded border radius (`BorderRadius.circular(18)`)
/// - Signature blue underline animation on hover & active filter
/// - Task counts per month with clean indicator badges
class _AnimatedMonthFilterDropdown extends StatefulWidget {
  final bool isDark;
  final String selectedMonth;
  final List<String> months;
  final ValueChanged<String> onSelected;
  final Map<String, int> monthCounts;

  const _AnimatedMonthFilterDropdown({
    required this.isDark,
    required this.selectedMonth,
    required this.months,
    required this.onSelected,
    required this.monthCounts,
  });

  @override
  State<_AnimatedMonthFilterDropdown> createState() => _AnimatedMonthFilterDropdownState();
}

class _AnimatedMonthFilterDropdownState extends State<_AnimatedMonthFilterDropdown> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isFiltered = widget.selectedMonth != 'All';
    final displayText = widget.selectedMonth == 'All' ? 'All Months' : widget.selectedMonth;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: TooltipVisibility(
        visible: false,
        child: Theme(
          data: Theme.of(context).copyWith(
            hoverColor: Colors.transparent,
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
          ),
          child: PopupMenuButton<String>(
          initialValue: widget.selectedMonth,
          position: PopupMenuPosition.under,
          offset: const Offset(0, 8),
          elevation: 10,
          borderRadius: BorderRadius.circular(30),
          constraints: const BoxConstraints(minWidth: 190, maxHeight: 380),
          shadowColor: Colors.black.withValues(alpha: widget.isDark ? 0.45 : 0.12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: widget.isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : const Color(0xFFE2E8F0),
              width: 1.0,
            ),
          ),
          color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
          tooltip: '',
          onSelected: widget.onSelected,
        itemBuilder: (context) {
          return widget.months.map((m) {
            final isSel = widget.selectedMonth == m;
            final label = m == 'All' ? 'All Months' : m;
            final count = widget.monthCounts[m];

            return PopupMenuItem<String>(
              value: m,
              padding: EdgeInsets.zero,
              height: 40,
              child: ApexMenuHoverTile(
                label: label,
                isDark: widget.isDark,
                isSelected: isSel,
                leading: Icon(
                  m == 'All' ? LucideIcons.calendarDays : LucideIcons.calendar,
                  size: 14,
                  color: isSel
                      ? AppColors.primary
                      : (widget.isDark ? Colors.white54 : const Color(0xFF64748B)),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (count != null && count > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: isSel
                              ? AppColors.primary.withValues(alpha: 0.15)
                              : (widget.isDark ? Colors.white10 : const Color(0xFFF1F5F9)),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: isSel
                                ? AppColors.primary
                                : (widget.isDark ? Colors.white70 : const Color(0xFF64748B)),
                          ),
                        ),
                      ),
                    if (isSel)
                      const Icon(LucideIcons.check, size: 14, color: AppColors.primary),
                  ],
                ),
              ),
            );
          }).toList();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: isFiltered
                ? (widget.isDark
                    ? AppColors.primary.withValues(alpha: 0.15)
                    : AppColors.primary.withValues(alpha: 0.08))
                : (widget.isDark ? AppColors.cardDark : Colors.white),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: isFiltered
                  ? AppColors.primary.withValues(alpha: 0.6)
                  : (_isHovered
                      ? AppColors.primary.withValues(alpha: 0.3)
                      : (widget.isDark ? Colors.white10 : const Color(0xFFE2E8F0))),
              width: isFiltered ? 1.4 : 1.0,
            ),
            boxShadow: isFiltered
                ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isFiltered ? LucideIcons.calendarCheck : LucideIcons.calendar,
                    size: 14,
                    color: isFiltered
                        ? AppColors.primary
                        : (widget.isDark ? Colors.white70 : const Color(0xFF64748B)),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    displayText,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isFiltered ? FontWeight.w600 : FontWeight.w500,
                      color: isFiltered
                          ? AppColors.primary
                          : (widget.isDark ? Colors.white : const Color(0xFF1E293B)),
                    ),
                  ),
                  if (isFiltered) ...[
                    const SizedBox(width: 5),
                    GestureDetector(
                      onTap: () {
                        widget.onSelected('All');
                      },
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: widget.isDark
                              ? Colors.white12
                              : Colors.black.withValues(alpha: 0.06),
                        ),
                        child: Icon(
                          LucideIcons.x,
                          size: 11,
                          color: isFiltered ? AppColors.primary : Colors.grey,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 5),
                  Icon(
                    LucideIcons.chevronDown,
                    size: 13,
                    color: isFiltered
                        ? AppColors.primary
                        : (widget.isDark ? Colors.white54 : const Color(0xFF94A3B8)),
                  ),
                ],
              ),
              // Blue expanding underline animation
              Positioned(
                bottom: -2,
                left: 4,
                right: 4,
                child: TweenAnimationBuilder<double>(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  tween: Tween<double>(
                    begin: 0.0,
                    end: isFiltered ? 1.0 : 0.0,
                  ),
                  builder: (context, factor, child) {
                    if (factor <= 0.01) return const SizedBox.shrink();
                    return Center(
                      child: FractionallySizedBox(
                        widthFactor: factor,
                        child: Container(
                          height: 2.2,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(2),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary.withValues(alpha: 0.6),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ],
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
    ),
  ),
);
  }
}

