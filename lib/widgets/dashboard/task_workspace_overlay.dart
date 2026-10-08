import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../providers/auth_provider.dart';
import '../../providers/impersonation_provider.dart';
import '../../providers/today_tasks_provider.dart';
import '../../models/today_task_model.dart';
import 'dialogs/add_today_task_dialog.dart';
import 'desktop_scroll_propagator.dart';
import '../tasks/task_date_navigator.dart';
import '../tasks/task_row_item.dart';

// ══════════════════════════════════════════════════════════════════════════════
//  Public API
//  Call this from anywhere on the Dashboard — no routing, no page push.
// ══════════════════════════════════════════════════════════════════════════════

bool _isWorkspaceOpen = false;

@visibleForTesting
void resetTaskWorkspaceState() {
  _isWorkspaceOpen = false;
}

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

    // ── Reactive State & Date Semantics ──────────────────────────────────────
    final rawTasks = ref.watch(todayTasksProvider);
    final stats = ref.watch(taskStatsProvider);
    final selectedDate = ref.watch(todayTasksSelectedDateProvider);

    final startOfSelectedDay = DateTime(selectedDate.year, selectedDate.month, selectedDate.day);
    final endOfSelectedDay = startOfSelectedDay.add(const Duration(days: 1));

    final impersonation = ref.watch(impersonationProvider);
    final currentUser = ref.watch(currentUserProvider).value;
    final isImpersonating = impersonation.isImpersonating;
    final currentAdminId = isImpersonating
        ? (impersonation.impersonatedEmployeeId ?? '')
        : (currentUser?.employeeId ?? currentUser?.uid ?? '');

    final validTasks = rawTasks.where((t) {
      if (t.taskDate != null) {
        if (t.taskDate!.isAfter(endOfSelectedDay) || t.taskDate!.isAtSameMomentAs(endOfSelectedDay)) {
          return false;
        }
      }

      // Privacy Rule: Personal tasks are strictly private to their creator
      if (t.isPersonalTask) {
        final isOtherPersonPersonal = (t.createdBy != null &&
                t.createdBy!.isNotEmpty &&
                t.createdBy != currentAdminId) ||
            (t.assignedTo != null &&
                t.assignedTo!.isNotEmpty &&
                t.assignedTo != currentAdminId &&
                t.assignedAt == null);
        if (isOtherPersonPersonal) return false;
      }

      return true;
    }).toList();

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
                  ),

                  // ── 2. Title + Subtitle + CTA ───────────────────────────
                  _WorkspaceTitleBar(
                    isDark: isDark,
                    stats: stats,
                    onAddTask: () => showAddTodayTaskDialog(context),
                  ),

                  // ── 3. Stats Bar ────────────────────────────────────────
                  _WorkspaceStatsBar(isDark: isDark, stats: stats),

                  // ── 4. Toolbar & Undo Bar Slot ──────────────────────────
                  _WorkspaceToolbarSlot(isDark: isDark),
                  _WorkspaceUndoBanner(isDark: isDark),

                  // ── 5. Content — Scrollable Task List ───────────────────
                  Expanded(
                    child: validTasks.isEmpty
                        ? _WorkspaceEmptyState(
                            isDark: isDark,
                            onAddTask: () => showAddTodayTaskDialog(context),
                          )
                        : _WorkspaceTaskList(
                            tasks: validTasks,
                            isDark: isDark,
                            scrollController: _scrollController,
                          ),
                  ),

                  // ── 6. Footer ───────────────────────────────────────────
                  _WorkspaceFooter(isDark: isDark, total: validTasks.length),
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
//  1. Header  —  breadcrumb + date navigator + close button
// ══════════════════════════════════════════════════════════════════════════════

class _WorkspaceHeader extends StatelessWidget {
  final bool isDark;
  final VoidCallback onClose;

  const _WorkspaceHeader({
    required this.isDark,
    required this.onClose,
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
          const Icon(
            LucideIcons.checkSquare,
            size: 13,
            color: Color(0xFF10B981),
          ),
          const SizedBox(width: 5),
          const Text(
            'Task Management',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF10B981),
            ),
          ),

          const Spacer(),

          // Date Navigator in Header
          TaskDateNavigator(isDark: isDark),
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
      onEnter: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _hovered = true); }); },
      onExit: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _hovered = false); }); },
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
        'Incomplete',
        stats.totalCount - stats.completedCount,
        const Color(0xFF64748B),
        null,
      ),
      _PillData(
        'Completed',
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
//  4. Toolbar & Undo Banner
// ══════════════════════════════════════════════════════════════════════════════

class _WorkspaceToolbarSlot extends StatelessWidget {
  final bool isDark;
  const _WorkspaceToolbarSlot({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(24, 0, 24, 8),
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

class _WorkspaceUndoBanner extends ConsumerWidget {
  final bool isDark;
  const _WorkspaceUndoBanner({required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lastTask = ref.watch(todayTasksLastDeletedProvider);
    if (lastTask == null) return const SizedBox.shrink();

    final notifier = ref.read(todayTasksProvider.notifier);

    return Container(
      margin: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF6366F1).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFF6366F1).withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.trash2, size: 14, color: Color(0xFF6366F1)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Deleted "${lastTask.title}"',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          InkWell(
            onTap: () => notifier.undoLastDelete(),
            borderRadius: BorderRadius.circular(6),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                'Undo',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF6366F1),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  5. Task List  —  scrollable, using canonical TaskRowItem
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
              itemBuilder: (ctx, i) => TaskRowItem(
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
