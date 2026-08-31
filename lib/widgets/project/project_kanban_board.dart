import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../models/project_task_model.dart';
import '../../theme/app_colors.dart';
import '../../utils/workspace_utils.dart';

class ProjectKanbanBoard extends StatefulWidget {
  final String projectId;
  final List<ProjectTask> tasks;
  final bool isAdmin;
  final String? currentEmployeeName;
  final VoidCallback? onAddTask;
  final Function(String taskId, String newStatus, {String? notes}) onTaskStatusChanged;
  final Function(String taskId)? onDeleteTask;

  const ProjectKanbanBoard({
    super.key,
    required this.projectId,
    required this.tasks,
    required this.isAdmin,
    this.currentEmployeeName,
    this.onAddTask,
    required this.onTaskStatusChanged,
    this.onDeleteTask,
  });

  @override
  State<ProjectKanbanBoard> createState() => _ProjectKanbanBoardState();
}

class _ProjectKanbanBoardState extends State<ProjectKanbanBoard> {
  bool _isListView = false;
  String _searchQuery = '';
  String _selectedPriority = 'All';
  String _selectedAssignee = 'All';

  final List<String> _kanbanColumns = [
    'Pending',
    'In Progress',
    'Review',
    'Rework',
    'Completed',
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Filter tasks
    final filteredTasks = widget.tasks.where((task) {
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchesTitle = task.title.toLowerCase().contains(q);
        final matchesDesc = task.description.toLowerCase().contains(q);
        final matchesAssignee = (task.assignedEmployeeName ?? task.assignedTo).toLowerCase().contains(q);
        if (!matchesTitle && !matchesDesc && !matchesAssignee) return false;
      }

      if (_selectedPriority != 'All') {
        if (task.priority.toLowerCase() != _selectedPriority.toLowerCase()) return false;
      }

      if (_selectedAssignee != 'All') {
        final assignee = task.assignedEmployeeName ?? task.assignedTo;
        if (assignee != _selectedAssignee) return false;
      }

      return true;
    }).toList();

    // Unique assignees for filter
    final assignees = <String>{'All'};
    for (final t in widget.tasks) {
      final name = t.assignedEmployeeName ?? t.assignedTo;
      if (name.isNotEmpty) assignees.add(name);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ─── Filter & Toolbar Row ─────────────────────────────
        _buildFilterToolbar(isDark, assignees.toList()),
        const SizedBox(height: 16),

        // ─── Main Content (Kanban or List) ────────────────────
        if (_isListView)
          _buildListView(context, isDark, filteredTasks)
        else
          _buildKanbanBoard(context, isDark, filteredTasks),
      ],
    );
  }

  // ─── Filter & Toolbar ───────────────────────────────────────
  Widget _buildFilterToolbar(bool isDark, List<String> assignees) {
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

          // Priority Filter Dropdown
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
            child: PopupMenuButton<String>(
              initialValue: _selectedPriority,
              offset: const Offset(0, 42),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_selectedPriority != 'All') ...[
                    Icon(LucideIcons.flag, size: 12, color: _priorityColor(_selectedPriority)),
                    const SizedBox(width: 6),
                  ],
                  Text('Priority: $_selectedPriority', style: TextStyle(fontSize: 12, color: isDark ? Colors.white : Colors.black87)),
                  const SizedBox(width: 6),
                  const Icon(LucideIcons.chevronDown, size: 14),
                ],
              ),
              itemBuilder: (context) => ['All', 'High', 'Medium', 'Low'].map((p) {
                return PopupMenuItem(
                  value: p,
                  child: Row(
                    children: [
                      if (p != 'All') ...[
                        Icon(LucideIcons.flag, size: 12, color: _priorityColor(p)),
                        const SizedBox(width: 6),
                      ],
                      Text('Priority: $p'),
                    ],
                  ),
                );
              }).toList(),
              onSelected: (val) {
                setState(() => _selectedPriority = val);
              },
            ),
          ),
          const SizedBox(width: 10),

          // Assignee Filter (if multiple assignees exist)
          if (assignees.length > 2 && widget.isAdmin) ...[
            Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(8),
              ),
              child: PopupMenuButton<String>(
                initialValue: _selectedAssignee,
                offset: const Offset(0, 42),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_selectedAssignee == 'All' ? 'All Assignees' : _selectedAssignee, style: TextStyle(fontSize: 12, color: isDark ? Colors.white : Colors.black87), overflow: TextOverflow.ellipsis),
                    const SizedBox(width: 6),
                    const Icon(LucideIcons.chevronDown, size: 14),
                  ],
                ),
                itemBuilder: (context) => assignees.map((a) {
                  return PopupMenuItem(
                    value: a,
                    child: Text(a == 'All' ? 'All Assignees' : a, overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onSelected: (val) {
                  setState(() => _selectedAssignee = val);
                },
              ),
            ),
            const SizedBox(width: 10),
          ],

          // Add Task Button (for Admin)
          if (widget.isAdmin && widget.onAddTask != null) ...[
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: widget.onAddTask,
              icon: const Icon(LucideIcons.plus, size: 14),
              label: const Text('Add Task', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                side: BorderSide(color: AppColors.primary.withValues(alpha: 0.3)),
              ),
            ),
          ],
        ],
      ),
    );
  }


  // ─── 5-Column Drag-and-Drop Kanban Board ────────────────────
  Widget _buildKanbanBoard(BuildContext context, bool isDark, List<ProjectTask> tasks) {
    return SizedBox(
      height: 580,
      child: LayoutBuilder(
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

          if (isScrollable) {
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: boardContent,
            );
          } else {
            return boardContent;
          }
        },
      ),
    );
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
        // Don't accept if already in this column
        if (_matchesColumn(draggedTask.status, colName)) return false;
        return true;
      },
      onAcceptWithDetails: (details) {
        final draggedTask = details.data;
        _handleDrop(context, draggedTask, colName);
      },
      builder: (context, candidateData, rejectedData) {
        final isHovered = candidateData.isNotEmpty;

        return Container(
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
                  Row(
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
                      Text(
                        colName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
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
                        child: Text(
                          isHovered ? 'Drop task here' : 'No tasks',
                          style: TextStyle(
                            fontSize: 12,
                            fontStyle: isHovered ? FontStyle.italic : FontStyle.normal,
                            color: isHovered
                                ? accentColor
                                : (isDark ? Colors.white24 : Colors.grey.shade400),
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: colTasks.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final task = colTasks[index];
                          return _buildDraggableTaskCard(context, task, isDark, colName);
                        },
                      ),
              ),
            ],
          ),
        ),
        );
      },
    );
  }

  // ─── Draggable Task Card ────────────────────────────────────
  Widget _buildDraggableTaskCard(
    BuildContext context,
    ProjectTask task,
    bool isDark,
    String currentColName,
  ) {
    final cardWidget = _buildTaskCardContent(context, task, isDark, currentColName);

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

  // ─── Task Card UI ───────────────────────────────────────────
  Widget _buildTaskCardContent(
    BuildContext context,
    ProjectTask task,
    bool isDark,
    String currentColName,
  ) {
    final statusColor = _statusColor(task.status);
    final priorityClr = _priorityColor(task.priority);
    final assigneeName = task.assignedEmployeeName ?? task.assignedTo;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: currentColName == 'Rework'
              ? const Color(0xFFF59E0B).withValues(alpha: 0.4)
              : (isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag Handle & Title
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  task.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    height: 1.2,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              PopupMenuButton<String>(
                icon: const Icon(LucideIcons.moreVertical, size: 16, color: Colors.grey),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 120),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                offset: const Offset(0, 32),
                onSelected: (val) {
                  if (val == 'delete' && widget.onDeleteTask != null) {
                    widget.onDeleteTask!(task.id);
                  }
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(LucideIcons.trash2, size: 14, color: AppColors.error),
                        SizedBox(width: 8),
                        Text('Delete', style: TextStyle(color: AppColors.error, fontSize: 13, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (task.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              task.description,
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                height: 1.3,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 10),

          // Badges: Priority + Assignee + Due Date
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Priority Chip
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                decoration: BoxDecoration(
                  color: priorityClr.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.flag, size: 10, color: priorityClr),
                    const SizedBox(width: 3),
                    Text(
                      task.priority,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: priorityClr,
                      ),
                    ),
                  ],
                ),
              ),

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
                  ElevatedButton.icon(
                    onPressed: () => widget.onTaskStatusChanged(task.id, 'In Progress'),
                    icon: const Icon(LucideIcons.play, size: 11),
                    label: const Text('Start', style: TextStyle(fontSize: 11)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      elevation: 0,
                    ),
                  ),
                if (task.status == 'In Progress' || task.status == 'Rework' || task.status == 'Rejected')
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _showSubmitModal(context, task),
                      icon: const Icon(LucideIcons.send, size: 11),
                      label: const Text('Submit Review', style: TextStyle(fontSize: 11)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        elevation: 0,
                      ),
                    ),
                  ),
                if (task.status == 'Ready for Review' || task.status == 'Review') ...[
                  if (widget.isAdmin) ...[
                    // Admin can directly Approve or Reject
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () => widget.onTaskStatusChanged(task.id, 'Completed'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.success,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                minimumSize: Size.zero,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                              ),
                              child: const Text('Approve', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => widget.onTaskStatusChanged(task.id, 'Rework'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.warning,
                                side: const BorderSide(color: AppColors.warning),
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                minimumSize: Size.zero,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                              ),
                              child: const Text('Rework', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    const Expanded(
                      child: Text(
                        'Under Admin Review...',
                        style: TextStyle(fontStyle: FontStyle.italic, fontSize: 10.5, color: AppColors.primary),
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

    // Role check: If employee is dragging to Review, show submit notes dialog
    if (!widget.isAdmin && (newStatus == 'Review' || newStatus == 'Ready for Review')) {
      _showSubmitModal(context, task);
      return;
    }

    // Role check: If non-admin employee tries to move directly to Completed
    if (!widget.isAdmin && newStatus == 'Completed') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tasks must be submitted for Admin Review before marking as Completed.'),
          backgroundColor: AppColors.warning,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Fire status change
    widget.onTaskStatusChanged(task.id, newStatus);
  }

  void _showSubmitModal(BuildContext context, ProjectTask task) {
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
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Submit'),
          ),
        ],
      ),
    );
  }

  // ─── Helpers ────────────────────────────────────────────────
  bool _matchesColumn(String status, String colName) {
    final s = status.toLowerCase();
    switch (colName) {
      case 'Pending':
        return s == 'pending' || s == 'onhold';
      case 'In Progress':
        return s == 'in progress' || s == 'running';
      case 'Review':
        return s == 'review' || s == 'ready for review';
      case 'Rework':
        return s == 'rework';
      case 'Completed':
        return s == 'completed' || s == 'done' || s == 'approved' || s == 'rejected';
      default:
        return false;
    }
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
      case 'Urgent':
        return AppColors.error;
      case 'Medium':
        return AppColors.warning;
      default:
        return AppColors.info;
    }
  }
}
