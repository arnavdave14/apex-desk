import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../providers/today_tasks_provider.dart';
import '../../models/today_task_model.dart';
import 'dialogs/add_today_task_dialog.dart';
import 'task_workspace_overlay.dart';
import 'desktop_scroll_propagator.dart';
import 'premium_content_card.dart';
import 'premium_list_row.dart';
import 'package:project_office/utils/workspace_utils.dart';

const _kMaxVisibleTasks = 5;

// ═══════════════════════════════════════════════════════════════════════════════
//  Section Widget
// ═══════════════════════════════════════════════════════════════════════════════

class TodayTasksSection extends ConsumerStatefulWidget {
  const TodayTasksSection({super.key});

  @override
  ConsumerState<TodayTasksSection> createState() => _TodayTasksSectionState();
}

class _TodayTasksSectionState extends ConsumerState<TodayTasksSection> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(todayTasksProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final pendingCount = tasks
        .where((t) => t.isPending || t.isInProgress)
        .length;
    final totalCount = tasks.length;
    final visibleCount = totalCount > _kMaxVisibleTasks
        ? _kMaxVisibleTasks
        : totalCount;

    return PremiumContentCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ────────────────────────────────────────────────────────
          PremiumCardHeader(
            icon: const Icon(
              LucideIcons.checkCircle,
              color: Color(0xFF10B981),
              size: 18,
            ),
            title: "Today's Tasks",
            iconBackgroundColor: const Color(
              0xFF10B981,
            ).withValues(alpha: 0.15),
            trailing: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    "$pendingCount Active",
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                InkWell(
                  onTap: () => showAddTodayTaskDialog(context),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF6366F1), Color(0xFF4F46E5)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.3),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(LucideIcons.plus, size: 14, color: Colors.white),
                        SizedBox(width: 4),
                        Text(
                          'Add Task',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Task List ──────────────────────────────────────────────────────
          if (tasks.isEmpty)
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      LucideIcons.checkSquare,
                      size: 36,
                      color: isDark ? Colors.white24 : Colors.black26,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'All caught up for today!',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () => showAddTodayTaskDialog(context),
                      icon: const Icon(LucideIcons.plus, size: 14),
                      label: const Text('Create your first task'),
                    ),
                  ],
                ),
              ),
            )
          else
            Expanded(
              child: DesktopScrollPropagator(
                childController: _scrollController,
                child: RawScrollbar(
                  controller: _scrollController,
                  thumbColor: isDark ? Colors.white24 : Colors.black26,
                  radius: const Radius.circular(4),
                  thickness: 4,
                  child: ListView.separated(
                    controller: _scrollController,
                    physics: const ClampingScrollPhysics(),
                    itemCount: tasks.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 5),
                    itemBuilder: (context, index) => _TaskRow(
                      key: ValueKey(tasks[index].id),
                      task: tasks[index],
                      isDark: isDark,
                    ),
                  ),
                ),
              ),
            ),

          // ── Footer ────────────────────────────────────────────────────────
          if (tasks.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              height: 1,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.05),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Showing $visibleCount of $totalCount Tasks',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white38 : Colors.black45,
                  ),
                ),
                GestureDetector(
                  onTap: () => showTaskWorkspace(context),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Row(
                      children: [
                        Text(
                          'View Details',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          LucideIcons.arrowRight,
                          size: 13,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  Task Row
// ═══════════════════════════════════════════════════════════════════════════════

class _TaskRow extends ConsumerStatefulWidget {
  final TodayTask task;
  final bool isDark;

  const _TaskRow({super.key, required this.task, required this.isDark});

  @override
  ConsumerState<_TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends ConsumerState<_TaskRow> {


  void _confirmDelete() {
    showWorkspaceDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Task'),
        content: Text(
          'Are you sure you want to delete "${widget.task.title}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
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

    return PremiumListRow(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: Row(
        children: [
          // ── 1. Checkbox ─────────────────────────────────────────────
          InkWell(
            onTap: () =>
                ref.read(todayTasksProvider.notifier).toggleTaskStatus(task.id),
            borderRadius: BorderRadius.circular(5),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: isCompleted
                    ? const Color(0xFF10B981)
                    : isInProgress
                    ? const Color(0xFF6366F1).withValues(alpha: 0.15)
                    : (isDark ? Colors.white10 : Colors.black12),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: isCompleted
                      ? const Color(0xFF10B981)
                      : isInProgress
                      ? const Color(0xFF6366F1)
                      : (isDark ? Colors.white30 : Colors.black26),
                ),
              ),
              child: isCompleted
                  ? const Icon(LucideIcons.check, size: 13, color: Colors.white)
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

          // ── 2. Title ────────────────────────────────────────────────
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
                if (isOverdue && !isCompleted)
                  const Text(
                    'Overdue',
                    style: TextStyle(
                      fontSize: 10,
                      color: Color(0xFFEF4444),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),

          // ── 3. Assignment Badge ─────────────────────────────────────
          _Badge(
            text: task.isPersonal ? 'Personal' : task.assignedEmployeeName,
            emoji: task.isPersonal ? '👤' : '👥',
            bgColor:
                (task.isPersonal
                        ? const Color(0xFF6366F1)
                        : const Color(0xFF8B5CF6))
                    .withValues(alpha: 0.1),
            textColor: task.isPersonal
                ? const Color(0xFF6366F1)
                : const Color(0xFF8B5CF6),
          ),
          const SizedBox(width: 5),

          // ── 4. Priority Chip ────────────────────────────────────────
          _Badge(
            text: task.priority,
            bgColor: task.priorityColor.withValues(alpha: 0.1),
            textColor: task.priorityColor,
          ),
          const SizedBox(width: 5),

          // ── 5. Due Date ─────────────────────────────────────────────
          if (task.dueDate != null) ...[
            Icon(
              LucideIcons.clock,
              size: 11,
              color: isOverdue
                  ? const Color(0xFFEF4444)
                  : (isDark ? Colors.white38 : Colors.black38),
            ),
            const SizedBox(width: 3),
            Text(
              _formatDue(task.dueDate!),
              style: TextStyle(
                fontSize: 11,
                color: isOverdue
                    ? const Color(0xFFEF4444)
                    : (isDark ? Colors.white38 : Colors.black45),
                fontWeight: isOverdue ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
            const SizedBox(width: 4),
          ],

          // ── 6. Three-dot menu ───────────────────────────────────────
          _TaskMenu(task: task, isDark: isDark, onDelete: _confirmDelete),
        ],
      ),
    );
  }

  String _formatDue(DateTime dt) {
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return DateFormat('h:mm a').format(dt);
    }
    return DateFormat('MMM d').format(dt);
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  Shared Badge chip
// ═══════════════════════════════════════════════════════════════════════════════

class _Badge extends StatelessWidget {
  final String text;
  final String? emoji;
  final Color bgColor;
  final Color textColor;

  const _Badge({
    required this.text,
    this.emoji,
    required this.bgColor,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (emoji != null) ...[
            Text(emoji!, style: const TextStyle(fontSize: 10)),
            const SizedBox(width: 3),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  Three-dot Context Menu
// ═══════════════════════════════════════════════════════════════════════════════

class _TaskMenu extends ConsumerWidget {
  final TodayTask task;
  final bool isDark;
  final VoidCallback onDelete;

  const _TaskMenu({
    required this.task,
    required this.isDark,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(todayTasksProvider.notifier);
    final nextStatus = _nextStatus(task.status);

    return PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      icon: Icon(
        LucideIcons.moreVertical,
        size: 15,
        color: isDark ? Colors.white38 : Colors.black38,
      ),
      tooltip: 'Options',
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      itemBuilder: (_) => [
        // Edit
        PopupMenuItem(
          value: 'edit',
          child: _menuRow(
            LucideIcons.edit2,
            'Edit Task',
            isDark ? Colors.white70 : Colors.black87,
          ),
        ),
        // Cycle status
        PopupMenuItem(
          value: 'status',
          child: _menuRow(
            _statusIcon(nextStatus),
            'Mark $nextStatus',
            TodayTask.statusColorFor(nextStatus),
          ),
        ),
        // Duplicate
        PopupMenuItem(
          value: 'duplicate',
          child: _menuRow(
            LucideIcons.copy,
            'Duplicate',
            isDark ? Colors.white70 : Colors.black87,
          ),
        ),
        const PopupMenuDivider(),
        // Delete
        PopupMenuItem(
          value: 'delete',
          child: _menuRow(
            LucideIcons.trash2,
            'Delete',
            const Color(0xFFEF4444),
          ),
        ),
      ],
      onSelected: (v) {
        switch (v) {
          case 'edit':
            showAddTodayTaskDialog(context, editTask: task);
            break;
          case 'status':
            notifier.setStatus(task.id, nextStatus);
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

  String _nextStatus(String current) {
    switch (current) {
      case 'Pending':
        return 'In Progress';
      case 'In Progress':
        return 'Completed';
      default:
        return 'Pending';
    }
  }

  IconData _statusIcon(String status) {
    switch (status) {
      case 'In Progress':
        return LucideIcons.timerReset;
      case 'Completed':
        return LucideIcons.checkCircle;
      default:
        return LucideIcons.circle;
    }
  }

  Widget _menuRow(IconData icon, String label, Color color) {
    return Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: color == Colors.black87 || color == Colors.white70
                ? null
                : color,
          ),
        ),
      ],
    );
  }
}
