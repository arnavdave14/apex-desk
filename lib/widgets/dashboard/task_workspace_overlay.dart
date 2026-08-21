import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../providers/today_tasks_provider.dart';
import '../../models/today_task_model.dart';
import 'dialogs/add_today_task_dialog.dart';
import 'desktop_scroll_propagator.dart';
import 'package:project_office/utils/workspace_utils.dart';

// ══════════════════════════════════════════════════════════════════════════════
//  Public API
//  Call this from anywhere on the Dashboard — no routing, no page push.
// ══════════════════════════════════════════════════════════════════════════════

bool _isWorkspaceOpen = false;

/// Opens the Task Management Workspace as a full-screen modal overlay.
/// The Dashboard remains visible and interactive behind the dim barrier.
/// ESC key or tapping outside dismisses the workspace.
Future<void> showTaskWorkspace(BuildContext context) async {
  if (_isWorkspaceOpen) return;
  _isWorkspaceOpen = true;
  try {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close Task Workspace',
      barrierColor: Colors.black.withValues(alpha: 0.54),
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (ctx, _, __) => const _TaskWorkspaceDialog(),
      transitionBuilder: (ctx, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInQuart,
        );
        return FadeTransition(
          opacity: Tween<double>(begin: 0.0, end: 1.0).animate(curved),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  } finally {
    _isWorkspaceOpen = false;
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  Workspace Shell — ConsumerStatefulWidget for reactive state
// ══════════════════════════════════════════════════════════════════════════════

class _TaskWorkspaceDialog extends ConsumerStatefulWidget {
  const _TaskWorkspaceDialog();

  @override
  ConsumerState<_TaskWorkspaceDialog> createState() =>
      _TaskWorkspaceDialogState();
}

class _TaskWorkspaceDialogState extends ConsumerState<_TaskWorkspaceDialog> {
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    // Request focus so ESC key works immediately
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context, rootNavigator: true).pop();

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // ── Reactive state — auto-rebuilds on any task mutation ───────────────
    final tasks = ref.watch(todayTasksProvider);
    final stats = ref.watch(taskStatsProvider);

    return KeyboardListener(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          _close();
        }
      },
      child: Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: size.width * 0.92,
            height: size.height * 0.88,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFFBFCFE),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.07)
                    : Colors.black.withValues(alpha: 0.06),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.12),
                  blurRadius: 64,
                  spreadRadius: -4,
                  offset: const Offset(0, 24),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── 1. Workspace Header ─────────────────────────────────
                  _WorkspaceHeader(
                    isDark: isDark,
                    onClose: _close,
                    onAddTask: () => showAddTodayTaskDialog(context),
                  ),

                  // ── 2. Title + Subtitle + CTA ───────────────────────────
                  _WorkspaceTitleBar(
                    isDark: isDark,
                    stats: stats,
                    onAddTask: () => showAddTodayTaskDialog(context),
                  ),

                  // ── 3. Stats Bar ────────────────────────────────────────
                  _WorkspaceStatsBar(isDark: isDark, stats: stats),

                  // ── 4. Toolbar Slot ─────────────────────────────────────
                  //    Architectural slot reserved for future features:
                  //    Search, Filters, Calendar, Analytics, Tabs.
                  //    Left intentionally minimal — do NOT add features here yet.
                  _WorkspaceToolbarSlot(isDark: isDark),

                  // ── 5. Content — Scrollable Task List ───────────────────
                  //    Fully reactive: rebuilds on every task mutation.
                  Expanded(
                    child: tasks.isEmpty
                        ? _WorkspaceEmptyState(
                            isDark: isDark,
                            onAddTask: () => showAddTodayTaskDialog(context),
                          )
                        : _WorkspaceTaskList(
                            tasks: tasks,
                            isDark: isDark,
                            scrollController: _scrollController,
                          ),
                  ),

                  // ── 6. Footer ───────────────────────────────────────────
                  _WorkspaceFooter(isDark: isDark, total: tasks.length),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  1. Header  —  breadcrumb + close button
// ══════════════════════════════════════════════════════════════════════════════

class _WorkspaceHeader extends StatelessWidget {
  final bool isDark;
  final VoidCallback onClose;
  final VoidCallback onAddTask;

  const _WorkspaceHeader({
    required this.isDark,
    required this.onClose,
    required this.onAddTask,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.03)
            : Colors.black.withValues(alpha: 0.02),
        border: Border(
          bottom: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
      ),
      child: Row(
        children: [
          // Close button
          _HeaderIconBtn(
            icon: LucideIcons.x,
            tooltip: 'Close (ESC)',
            isDark: isDark,
            onTap: onClose,
          ),
          const SizedBox(width: 16),

          // Breadcrumb
          Icon(
            LucideIcons.layoutDashboard,
            size: 13,
            color: isDark ? Colors.white38 : Colors.black38,
          ),
          const SizedBox(width: 6),
          Text(
            'Dashboard',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Icon(
              LucideIcons.chevronRight,
              size: 12,
              color: isDark ? Colors.white24 : Colors.black26,
            ),
          ),
          Icon(
            LucideIcons.checkSquare,
            size: 13,
            color: const Color(0xFF10B981),
          ),
          const SizedBox(width: 5),
          Text(
            'Task Management',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF10B981),
            ),
          ),
          const Spacer(),

          // Date chip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              DateFormat('EEE, MMM d, yyyy').format(DateTime.now()),
              style: TextStyle(
                fontSize: 11,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderIconBtn extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final bool isDark;
  final VoidCallback onTap;

  const _HeaderIconBtn({
    required this.icon,
    required this.tooltip,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_HeaderIconBtn> createState() => _HeaderIconBtnState();
}

class _HeaderIconBtnState extends State<_HeaderIconBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: _hovered
                  ? (widget.isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : Colors.black.withValues(alpha: 0.06))
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              widget.icon,
              size: 15,
              color: widget.isDark ? Colors.white60 : Colors.black54,
            ),
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  2. Title Bar  —  title + subtitle + Add Task CTA
// ══════════════════════════════════════════════════════════════════════════════

class _WorkspaceTitleBar extends StatelessWidget {
  final bool isDark;
  final TaskStats stats;
  final VoidCallback onAddTask;

  const _WorkspaceTitleBar({
    required this.isDark,
    required this.stats,
    required this.onAddTask,
  });

  @override
  Widget build(BuildContext context) {
    final active = stats.totalCount - stats.completedCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Icon
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF10B981), Color(0xFF059669)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF10B981).withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              LucideIcons.checkSquare,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 16),

          // Text
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Task Management',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.3,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$active active task${active == 1 ? '' : 's'}'
                  ' · ${stats.completedCount} completed'
                  ' · ${stats.overdueCount > 0 ? '${stats.overdueCount} overdue' : 'none overdue'}',
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),

          // Add Task CTA
          FilledButton.icon(
            onPressed: onAddTask,
            icon: const Icon(LucideIcons.plus, size: 16),
            label: const Text(
              'New Task',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  3. Stats Bar  —  live reactive pills
// ══════════════════════════════════════════════════════════════════════════════

class _WorkspaceStatsBar extends StatelessWidget {
  final bool isDark;
  final TaskStats stats;

  const _WorkspaceStatsBar({required this.isDark, required this.stats});

  @override
  Widget build(BuildContext context) {
    final pills = [
      _PillData('Total', stats.totalCount, const Color(0xFF6366F1), '📋'),
      _PillData(
        '👤 Personal',
        stats.personalPending,
        const Color(0xFF6366F1),
        null,
      ),
      _PillData(
        '👥 Assigned',
        stats.assignedPending,
        const Color(0xFF8B5CF6),
        null,
      ),
      _PillData(
        '🔄 In Progress',
        stats.inProgressCount,
        const Color(0xFF3B82F6),
        null,
      ),
      _PillData(
        '✓ Completed',
        stats.completedCount,
        const Color(0xFF10B981),
        null,
      ),
      _PillData('⏰ Overdue', stats.overdueCount, const Color(0xFFEF4444), null),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: pills.map((p) {
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _StatPill(data: p, isDark: isDark),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _PillData {
  final String label;
  final int value;
  final Color color;
  final String? emoji;
  _PillData(this.label, this.value, this.color, this.emoji);
}

class _StatPill extends StatelessWidget {
  final _PillData data;
  final bool isDark;

  const _StatPill({required this.data, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: data.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: data.color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${data.value}',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: data.color,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            data.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  4. Toolbar Slot  —  architectural slot for future tools
//     Search · Filter · Calendar · Analytics · Tabs will live here.
//     DO NOT add features to this slot yet.
// ══════════════════════════════════════════════════════════════════════════════

class _WorkspaceToolbarSlot extends StatelessWidget {
  final bool isDark;
  const _WorkspaceToolbarSlot({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      height: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            isDark
                ? Colors.white.withValues(alpha: 0.1)
                : Colors.black.withValues(alpha: 0.08),
            Colors.transparent,
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  5. Task List  —  scrollable, fully reactive
// ══════════════════════════════════════════════════════════════════════════════

class _WorkspaceTaskList extends StatelessWidget {
  final List<TodayTask> tasks;
  final bool isDark;
  final ScrollController scrollController;

  const _WorkspaceTaskList({
    required this.tasks,
    required this.isDark,
    required this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.025)
              : Colors.black.withValues(alpha: 0.015),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.05),
          ),
        ),
        child: DesktopScrollPropagator(
          childController: scrollController,
          child: RawScrollbar(
            controller: scrollController,
            thumbColor: isDark ? Colors.white24 : Colors.black26,
            radius: const Radius.circular(4),
            thickness: 4,
            child: ListView.separated(
              controller: scrollController,
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.all(8),
              itemCount: tasks.length,
              separatorBuilder: (_, __) => Container(
                height: 1,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                color: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.04),
              ),
              itemBuilder: (ctx, i) => _WorkspaceTaskRow(
                key: ValueKey(tasks[i].id),
                task: tasks[i],
                isDark: isDark,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  Workspace Task Row  —  reactive via provider
// ══════════════════════════════════════════════════════════════════════════════

class _WorkspaceTaskRow extends ConsumerStatefulWidget {
  final TodayTask task;
  final bool isDark;

  const _WorkspaceTaskRow({
    super.key,
    required this.task,
    required this.isDark,
  });

  @override
  ConsumerState<_WorkspaceTaskRow> createState() => _WorkspaceTaskRowState();
}

class _WorkspaceTaskRowState extends ConsumerState<_WorkspaceTaskRow> {
  bool _hovered = false;

  void _confirmDelete() {
    showWorkspaceDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Task'),
        content: Text(
          'Are you sure you want to delete "${widget.task.title}"?\nThis cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
            ),
            onPressed: () {
              ref.read(todayTasksProvider.notifier).deleteTask(widget.task.id);
              Navigator.pop(ctx);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final isDark = widget.isDark;
    final isCompleted = task.isCompleted;
    final isInProgress = task.isInProgress;
    final isOverdue = task.isOverdue;
    final notifier = ref.read(todayTasksProvider.notifier);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: _hovered
              ? (isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.025))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            // Checkbox
            GestureDetector(
              onTap: () => notifier.toggleTaskStatus(task.id),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: isCompleted
                      ? const Color(0xFF10B981)
                      : isInProgress
                      ? const Color(0xFF6366F1).withValues(alpha: 0.15)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: isCompleted
                        ? const Color(0xFF10B981)
                        : isInProgress
                        ? const Color(0xFF6366F1)
                        : (isDark ? Colors.white38 : Colors.black26),
                    width: 1.5,
                  ),
                ),
                child: isCompleted
                    ? const Icon(
                        LucideIcons.check,
                        size: 13,
                        color: Colors.white,
                      )
                    : isInProgress
                    ? const Icon(
                        LucideIcons.minus,
                        size: 13,
                        color: Color(0xFF6366F1),
                      )
                    : null,
              ),
            ),
            const SizedBox(width: 10),

            // Priority accent bar
            Container(
              width: 3,
              height: 36,
              decoration: BoxDecoration(
                color: isCompleted
                    ? Colors.transparent
                    : task.priorityColor.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 10),

            // Title + Description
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
                          ? (isDark ? Colors.white38 : Colors.black38)
                          : isOverdue
                          ? const Color(0xFFEF4444)
                          : (isDark ? Colors.white : const Color(0xFF0F172A)),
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
                  if (isOverdue && !isCompleted)
                    const Text(
                      'Overdue',
                      style: TextStyle(
                        fontSize: 10,
                        color: Color(0xFFEF4444),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),

            // Category
            _Chip(text: task.category, color: const Color(0xFF64748B)),
            const SizedBox(width: 5),

            // Assignment
            _Chip(
              text: task.isPersonal
                  ? '👤 Personal'
                  : '👥 ${task.assignedEmployeeName}',
              color: task.isPersonal
                  ? const Color(0xFF6366F1)
                  : const Color(0xFF8B5CF6),
            ),
            const SizedBox(width: 5),

            // Priority
            _Chip(text: task.priority, color: task.priorityColor),
            const SizedBox(width: 5),

            // Status
            _Chip(text: task.status, color: task.statusColor, filled: true),
            const SizedBox(width: 5),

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

            // Three-dot menu
            _RowMenu(task: task, isDark: isDark, onDelete: _confirmDelete),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  Row Context Menu
// ══════════════════════════════════════════════════════════════════════════════

class _RowMenu extends ConsumerWidget {
  final TodayTask task;
  final bool isDark;
  final VoidCallback onDelete;

  const _RowMenu({
    required this.task,
    required this.isDark,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(todayTasksProvider.notifier);

    return PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      icon: Icon(
        LucideIcons.moreVertical,
        size: 15,
        color: isDark ? Colors.white38 : Colors.black38,
      ),
      tooltip: 'Task options',
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      itemBuilder: (_) => [
        _mi(
          'edit',
          LucideIcons.edit2,
          'Edit Task',
          isDark ? Colors.white70 : Colors.black87,
        ),
        if (!task.isInProgress)
          _mi(
            'in_progress',
            LucideIcons.timerReset,
            'Mark In Progress',
            const Color(0xFF6366F1),
          ),
        if (!task.isCompleted)
          _mi(
            'complete',
            LucideIcons.checkCircle,
            'Mark Completed',
            const Color(0xFF10B981),
          ),
        if (!task.isPending)
          _mi(
            'pending',
            LucideIcons.circle,
            'Mark Pending',
            const Color(0xFFF59E0B),
          ),
        _mi(
          'duplicate',
          LucideIcons.copy,
          'Duplicate',
          isDark ? Colors.white70 : Colors.black87,
        ),
        const PopupMenuDivider(),
        _mi('delete', LucideIcons.trash2, 'Delete', const Color(0xFFEF4444)),
      ],
      onSelected: (v) {
        switch (v) {
          case 'edit':
            showAddTodayTaskDialog(context, editTask: task);
            break;
          case 'in_progress':
            notifier.setStatus(task.id, 'In Progress');
            break;
          case 'complete':
            notifier.setStatus(task.id, 'Completed');
            break;
          case 'pending':
            notifier.setStatus(task.id, 'Pending');
            break;
          case 'duplicate':
            notifier.duplicateTask(task.id);
            break;
          case 'delete':
            onDelete();
            break;
        }
      },
    );
  }

  PopupMenuItem<String> _mi(
    String value,
    IconData icon,
    String label,
    Color color,
  ) {
    return PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 10),
          Text(label, style: TextStyle(fontSize: 13, color: color)),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  Empty State
// ══════════════════════════════════════════════════════════════════════════════

class _WorkspaceEmptyState extends StatelessWidget {
  final bool isDark;
  final VoidCallback onAddTask;

  const _WorkspaceEmptyState({required this.isDark, required this.onAddTask});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              LucideIcons.clipboardList,
              size: 40,
              color: Color(0xFF10B981),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'No tasks yet',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Create your first task to get started',
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: onAddTask,
            icon: const Icon(LucideIcons.plus, size: 16),
            label: const Text('Create First Task'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  6. Footer
// ══════════════════════════════════════════════════════════════════════════════

class _WorkspaceFooter extends StatelessWidget {
  final bool isDark;
  final int total;

  const _WorkspaceFooter({required this.isDark, required this.total});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 14),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
      ),
      child: Row(
        children: [
          Text(
            '$total task${total == 1 ? '' : 's'} in workspace',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white38 : Colors.black45,
            ),
          ),
          const Spacer(),
          Text(
            'ESC to close',
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.white24 : Colors.black26,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : Colors.black.withValues(alpha: 0.08),
              ),
            ),
            child: Text(
              'Esc',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white38 : Colors.black38,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  Shared Widgets
// ══════════════════════════════════════════════════════════════════════════════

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
        color: color.withValues(alpha: filled ? 0.14 : 0.09),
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
