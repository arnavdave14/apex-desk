import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../providers/today_tasks_provider.dart';
import '../../providers/employees_provider.dart';
import '../../models/today_task_model.dart';
import '../../widgets/dashboard/dialogs/add_today_task_dialog.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';
import '../../widgets/common/apex_action_menu.dart';

// ═══════════════════════════════════════════════════════════════════════════════
//  Filter Enum
// ═══════════════════════════════════════════════════════════════════════════════

enum _Filter {
  all,
  personal,
  assigned,
  incomplete,
  completed;

  String get label {
    switch (this) {
      case _Filter.all:
        return 'All';
      case _Filter.personal:
        return '👤 Personal';
      case _Filter.assigned:
        return '👥 Assigned';
      case _Filter.incomplete:
        return 'Incomplete';
      case _Filter.completed:
        return 'Completed';
    }
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  Screen
// ═══════════════════════════════════════════════════════════════════════════════

class AdminTasksScreen extends ConsumerStatefulWidget {
  const AdminTasksScreen({super.key});

  @override
  ConsumerState<AdminTasksScreen> createState() => _AdminTasksScreenState();
}

class _AdminTasksScreenState extends ConsumerState<AdminTasksScreen> {
  _Filter _filter = _Filter.all;
  final _scrollCtrl = ScrollController();
  final _searchCtrl = TextEditingController();
  String _query = '';
  String? _selectedEmployeeName;

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── Filter logic ──────────────────────────────────────────────────────────

  List<TodayTask> _applyFilter(List<TodayTask> all) {
    List<TodayTask> result;
    switch (_filter) {
      case _Filter.personal:
        result = all.where((t) => t.isPersonal).toList();
        break;
      case _Filter.assigned:
        result = all.where((t) => t.isEmployee).toList();
        break;
      case _Filter.incomplete:
        result = all.where((t) => !t.isCompleted).toList();
        break;
      case _Filter.completed:
        result = all.where((t) => t.isCompleted).toList();
        break;
      case _Filter.all:
        result = all;
        break;
    }
    if (_selectedEmployeeName != null) {
      result = result.where((t) {
        final matchesName = t.assignedEmployeeName.isNotEmpty &&
            t.assignedEmployeeName.toLowerCase() == _selectedEmployeeName!.toLowerCase();
        final matchesId = t.assignedTo == _selectedEmployeeName;
        return matchesName || matchesId;
      }).toList();
    }
    if (_query.isNotEmpty) {
      result = result
          .where(
            (t) =>
                t.title.toLowerCase().contains(_query) ||
                t.description.toLowerCase().contains(_query) ||
                t.assignedEmployeeName.toLowerCase().contains(_query),
          )
          .toList();
    }
    return result;
  }

  int _count(_Filter f, List<TodayTask> all, TaskStats stats) {
    switch (f) {
      case _Filter.all:
        return all.length;
      case _Filter.personal:
        return all.where((t) => t.isPersonal).length;
      case _Filter.assigned:
        return all.where((t) => t.isEmployee).length;
      case _Filter.incomplete:
        return all.where((t) => !t.isCompleted).length;
      case _Filter.completed:
        return stats.completedCount;
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  Build
  // ═══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(todayTasksProvider);
    final stats = ref.watch(taskStatsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final filtered = _applyFilter(all);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          _buildHeader(isDark),
          const SizedBox(height: 18),

          // Stats row
          _buildStatsRow(isDark, stats),
          const SizedBox(height: 18),

          // Employee Workload Overview (Workload visibility only)
          _buildEmployeeWorkloadOverview(all, isDark),
          const SizedBox(height: 18),

          // Search + Add
          Row(
            children: [
              Expanded(child: _buildSearch(isDark)),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: () => showAddTodayTaskDialog(context),
                icon: const Icon(LucideIcons.plus, size: 15),
                label: const Text('Add Task', style: TextStyle(fontSize: 13)),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Filter chips
          _buildFilterChips(all, stats, isDark),
          const SizedBox(height: 14),

          // Count label
          _buildCountLabel(all, filtered, isDark),
          const SizedBox(height: 10),

          // List
          Expanded(
            child: filtered.isEmpty
                ? _buildEmpty(isDark)
                : _buildList(filtered, isDark),
          ),
        ],
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────

  Widget _buildHeader(bool isDark) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF10B981).withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            LucideIcons.checkSquare,
            color: Color(0xFF10B981),
            size: 22,
          ),
        ),
        const SizedBox(width: 14),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Task Management',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF1E293B),
              ),
            ),
            Text(
              DateFormat('EEEE, MMMM d, yyyy').format(DateTime.now()),
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white54 : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Stats Row ─────────────────────────────────────────────────────────────

  Widget _buildStatsRow(bool isDark, TaskStats stats) {
    final pills = [
      ('Total', stats.totalCount, const Color(0xFF6366F1)),
      ('👤 Personal', stats.personalPending, const Color(0xFF6366F1)),
      ('👥 Assigned', stats.assignedPending, const Color(0xFF8B5CF6)),
      ('Incomplete', stats.totalCount - stats.completedCount, const Color(0xFF64748B)),
      ('Completed', stats.completedCount, const Color(0xFF10B981)),
      ('⏰ Overdue', stats.overdueCount, const Color(0xFFEF4444)),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: pills.map((p) {
          return Padding(
            padding: const EdgeInsets.only(right: 10),
            child: _StatPill(
              label: p.$1,
              value: p.$2,
              color: p.$3,
              isDark: isDark,
            ),
          );
        }).toList(),
      ),
    );
  }

  // ── Employee Workload Overview ────────────────────────────────────────────

  Widget _buildEmployeeWorkloadOverview(List<TodayTask> all, bool isDark) {
    final employees = ref.watch(employeesProvider);
    if (employees.isEmpty) return const SizedBox.shrink();

    // Map workload for each employee
    final workloads = employees.map((emp) {
      final empTasks = all.where((t) {
        final matchesName = t.assignedEmployeeName.isNotEmpty &&
            t.assignedEmployeeName.toLowerCase() == emp.name.toLowerCase();
        final matchesId = t.assignedTo == emp.employeeId || t.assignedTo == emp.id;
        return matchesName || matchesId;
      }).toList();

      final total = empTasks.length;
      final completed = empTasks.where((t) => t.isCompleted).length;
      final incomplete = total - completed;

      return (
        name: emp.name,
        total: total,
        completed: completed,
        incomplete: incomplete,
      );
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Employee Task Overview',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : const Color(0xFF475569),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '· Workload visibility',
              style: TextStyle(
                fontSize: 11,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            ),
            if (_selectedEmployeeName != null) ...[
              const Spacer(),
              InkWell(
                onTap: () => setState(() => _selectedEmployeeName = null),
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.x, size: 12, color: isDark ? Colors.white60 : Colors.black54),
                      const SizedBox(width: 3),
                      Text(
                        'Show All',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white60 : Colors.black54,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: workloads.map((w) {
              final isSelected = _selectedEmployeeName?.toLowerCase() == w.name.toLowerCase();
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: InkWell(
                  onTap: () {
                    setState(() {
                      if (isSelected) {
                        _selectedEmployeeName = null;
                      } else {
                        _selectedEmployeeName = w.name;
                      }
                    });
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF6366F1).withValues(alpha: isDark ? 0.12 : 0.04)
                          : (isDark ? const Color(0xFF1E293B) : Colors.white),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected
                            ? const Color(0xFF6366F1).withValues(alpha: isDark ? 0.55 : 0.38)
                            : (isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.black.withValues(alpha: 0.06)),
                        width: 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          w.name,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: isSelected
                                ? const Color(0xFF6366F1)
                                : (isDark ? Colors.white : const Color(0xFF1E293B)),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${w.total} Tasks · ${w.completed} Completed · ${w.incomplete} Incomplete',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: isDark ? Colors.white54 : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  // ── Search ────────────────────────────────────────────────────────────────

  Widget _buildSearch(bool isDark) {
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      child: TextField(
        controller: _searchCtrl,
        style: TextStyle(
          fontSize: 13,
          color: isDark ? Colors.white : const Color(0xFF1E293B),
        ),
        decoration: InputDecoration(
          hintText: 'Search by title, description, employee…',
          hintStyle: TextStyle(
            fontSize: 12,
            color: isDark ? Colors.white38 : Colors.black38,
          ),
          prefixIcon: Icon(
            LucideIcons.search,
            size: 15,
            color: isDark ? Colors.white38 : Colors.black38,
          ),
          suffixIcon: _query.isNotEmpty
              ? IconButton(
                  icon: Icon(
                    LucideIcons.x,
                    size: 14,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() => _query = '');
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 11),
        ),
        onChanged: (v) => setState(() => _query = v.toLowerCase().trim()),
      ),
    );
  }

  // ── Filter Chips ──────────────────────────────────────────────────────────

  Widget _buildFilterChips(List<TodayTask> all, TaskStats stats, bool isDark) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _Filter.values.map((f) {
          final count = _count(f, all, stats);
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _FilterChip(
              label: f.label,
              count: count,
              isActive: _filter == f,
              isDark: isDark,
              onTap: () => setState(() => _filter = f),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ── Count Label ───────────────────────────────────────────────────────────

  Widget _buildCountLabel(
    List<TodayTask> all,
    List<TodayTask> filtered,
    bool isDark,
  ) {
    return Row(
      children: [
        Text(
          '${filtered.length} task${filtered.length == 1 ? '' : 's'}',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
        if (_selectedEmployeeName != null) ...[
          const SizedBox(width: 8),
          Text(
            '· for $_selectedEmployeeName',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF6366F1),
            ),
          ),
        ],
        if (_filter != _Filter.all || _query.isNotEmpty || _selectedEmployeeName != null) ...[
          const SizedBox(width: 8),
          Text(
            '· filtered from ${all.length} total',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ),
        ],
      ],
    );
  }

  // ── List ──────────────────────────────────────────────────────────────────

  Widget _buildList(List<TodayTask> tasks, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: RawScrollbar(
        controller: _scrollCtrl,
        thumbColor: isDark ? Colors.white24 : Colors.black26,
        radius: const Radius.circular(4),
        thickness: 4,
        child: ListView.separated(
          controller: _scrollCtrl,
          padding: const EdgeInsets.all(8),
          itemCount: tasks.length,
          separatorBuilder: (_, __) => Container(
            height: 1,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            color: isDark
                ? Colors.white.withValues(alpha: 0.04)
                : Colors.black.withValues(alpha: 0.04),
          ),
          itemBuilder: (_, i) => _WorkspaceRow(
            key: ValueKey(tasks[i].id),
            task: tasks[i],
            isDark: isDark,
          ),
        ),
      ),
    );
  }

  // ── Empty State ───────────────────────────────────────────────────────────

  Widget _buildEmpty(bool isDark) {
    final isFiltered = _filter != _Filter.all || _query.isNotEmpty;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isFiltered ? LucideIcons.filterX : LucideIcons.clipboardList,
            size: 48,
            color: isDark ? Colors.white24 : Colors.black26,
          ),
          const SizedBox(height: 16),
          Text(
            isFiltered ? 'No tasks match your filter' : 'No tasks yet',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isFiltered
                ? 'Try a different filter or search term'
                : 'Add your first task to get started',
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ),
          if (!isFiltered) ...[
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => showAddTodayTaskDialog(context),
              icon: const Icon(LucideIcons.plus, size: 15),
              label: const Text('Add First Task'),
            ),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  Workspace Task Row — full detail row
// ═══════════════════════════════════════════════════════════════════════════════

class _WorkspaceRow extends ConsumerStatefulWidget {
  final TodayTask task;
  final bool isDark;
  const _WorkspaceRow({super.key, required this.task, required this.isDark});

  @override
  ConsumerState<_WorkspaceRow> createState() => _WorkspaceRowState();
}

class _WorkspaceRowState extends ConsumerState<_WorkspaceRow> {
  bool _hovered = false;

  void _confirmDelete() async {
    final confirmed = await showDeleteConfirmationDialog(
      context,
      title: 'Delete Task?',
      message: 'Are you sure you want to delete "${widget.task.title}"?',
      confirmLabel: 'Delete',
      cancelLabel: 'Cancel',
    );

    if (confirmed == true && mounted) {
      ref.read(todayTasksProvider.notifier).deleteTask(widget.task.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final isDark = widget.isDark;
    final isCompleted = task.isCompleted;
    final isOverdue = task.isOverdue;
    final notifier = ref.read(todayTasksProvider.notifier);

    return MouseRegion(
      onEnter: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _hovered = true); }); },
      onExit: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _hovered = false); }); },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: _hovered
              ? (isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : const Color(0xFFF8FAFC))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            // Checkbox (Binary Incomplete / Completed)
            InkWell(
              onTap: () => notifier.toggleTaskStatus(task.id),
              borderRadius: BorderRadius.circular(5),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: isCompleted
                      ? const Color(0xFF10B981)
                      : (isDark ? Colors.white10 : Colors.black12),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: isCompleted
                        ? const Color(0xFF10B981)
                        : (isDark ? Colors.white30 : Colors.black26),
                  ),
                ),
                child: isCompleted
                    ? const Icon(
                        LucideIcons.check,
                        size: 13,
                        color: Colors.white,
                      )
                    : null,
              ),
            ),
            const SizedBox(width: 12),

            // Priority accent bar
            // Title + description
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 200),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isCompleted
                          ? (isDark ? Colors.white60 : const Color(0xFF64748B))
                          : isOverdue
                          ? const Color(0xFFEF4444)
                          : (isDark ? Colors.white : const Color(0xFF1E293B)),
                      decoration: isCompleted
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                    ),
                    child: Text(
                      task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (task.description.isNotEmpty)
                    Text(
                      task.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white38 : Colors.black45,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),

            // Assignment
            _Chip(
              text: task.isPersonal
                  ? '👤 Personal'
                  : '👥 ${task.assignedEmployeeName.isNotEmpty ? task.assignedEmployeeName : task.assignedTo ?? 'Assigned'}',
              color: task.isPersonal
                  ? const Color(0xFF6366F1)
                  : const Color(0xFF8B5CF6),
            ),
            const SizedBox(width: 6),

            // Status (Simple Incomplete / Completed)
            _Chip(
              text: isCompleted ? 'Completed' : 'Incomplete',
              color: isCompleted ? const Color(0xFF10B981) : const Color(0xFF64748B),
              filled: isCompleted,
            ),
            const SizedBox(width: 6),

            // Due date
            if (task.dueDate != null) ...[
              Icon(
                LucideIcons.clock,
                size: 12,
                color: isOverdue
                    ? const Color(0xFFEF4444)
                    : (isDark ? Colors.white38 : Colors.black38),
              ),
              const SizedBox(width: 4),
              Text(
                DateFormat(
                  task.isDueToday ? 'h:mm a' : 'MMM d',
                ).format(task.dueDate!),
                style: TextStyle(
                  fontSize: 11,
                  color: isOverdue
                      ? const Color(0xFFEF4444)
                      : (isDark ? Colors.white54 : Colors.black45),
                  fontWeight: isOverdue ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
              const SizedBox(width: 8),
            ],

            // Context menu
            _WorkspaceMenu(
              task: task,
              isDark: isDark,
              onDelete: _confirmDelete,
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  Workspace Row Menu — Edit / Status options / Duplicate / Delete
// ═══════════════════════════════════════════════════════════════════════════════

class _WorkspaceMenu extends ConsumerWidget {
  final TodayTask task;
  final bool isDark;
  final VoidCallback onDelete;

  const _WorkspaceMenu({
    required this.task,
    required this.isDark,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(todayTasksProvider.notifier);

    final List<ApexMenuItem<String>> items = [
      ApexMenuItem(
        value: 'edit',
        icon: LucideIcons.edit2,
        label: 'Edit Task',
        iconColor: isDark ? Colors.white70 : Colors.black87,
      ),
      if (task.isCompleted)
        ApexMenuItem(
          value: 'incomplete',
          icon: LucideIcons.rotateCcw,
          label: 'Mark Incomplete',
          iconColor: isDark ? Colors.white70 : Colors.black87,
        )
      else
        const ApexMenuItem(
          value: 'complete',
          icon: LucideIcons.checkCircle,
          label: 'Mark Completed',
          iconColor: Color(0xFF10B981),
          textColor: Color(0xFF10B981),
        ),
      const ApexMenuItem(
        value: 'delete',
        icon: LucideIcons.trash2,
        label: 'Delete Task',
        isDestructive: true,
      ),
    ];

    return ApexActionMenu<String>(
      items: items,
      onSelected: (v) {
        switch (v) {
          case 'edit':
            showAddTodayTaskDialog(context, editTask: task);
            break;
          case 'complete':
            notifier.setStatus(task.id, 'Completed');
            break;
          case 'incomplete':
            notifier.setStatus(task.id, 'Pending');
            break;
          case 'delete':
            onDelete();
            break;
        }
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: 44,
          minHeight: 44,
        ),
        child: Center(
          child: Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(
              LucideIcons.moreVertical,
              size: 14,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  Reusable Stat Pill
// ═══════════════════════════════════════════════════════════════════════════════

class _StatPill extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final bool isDark;

  const _StatPill({
    required this.label,
    required this.value,
    required this.color,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  Reusable Filter Chip
// ═══════════════════════════════════════════════════════════════════════════════

class _FilterChip extends StatelessWidget {
  final String label;
  final int count;
  final bool isActive;
  final bool isDark;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.count,
    required this.isActive,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isActive
              ? primary.withValues(alpha: isDark ? 0.12 : 0.04)
              : (isDark ? const Color(0xFF1E293B) : Colors.white),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isActive
                ? primary.withValues(alpha: isDark ? 0.55 : 0.38)
                : (isDark
                      ? Colors.white.withValues(alpha: 0.1)
                      : Colors.black.withValues(alpha: 0.08)),
            width: 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                color: isActive
                    ? (isDark ? Colors.white : primary)
                    : (isDark ? Colors.white70 : Colors.black54),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isActive
                    ? primary.withValues(alpha: isDark ? 0.25 : 0.12)
                    : (isDark
                          ? Colors.white.withValues(alpha: 0.1)
                          : Colors.black.withValues(alpha: 0.07)),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: isActive
                      ? primary
                      : (isDark ? Colors.white70 : Colors.black54),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  Tiny inline chip
// ═══════════════════════════════════════════════════════════════════════════════

class _Chip extends StatelessWidget {
  final String text;
  final Color color;
  final bool filled;

  const _Chip({required this.text, required this.color, this.filled = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: filled
            ? color.withValues(alpha: 0.15)
            : color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(5),
        border: filled
            ? Border.all(color: color.withValues(alpha: 0.3), width: 0.5)
            : null,
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
