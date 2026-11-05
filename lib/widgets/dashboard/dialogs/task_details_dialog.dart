import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../models/today_task_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/impersonation_provider.dart';
import '../../../providers/today_tasks_provider.dart';
import '../../../theme/app_colors.dart';
import '../../dialogs/delete_confirmation_dialog.dart';
import 'add_today_task_dialog.dart';

/// Clean, responsive Task Details Dialog for ApexDesk.
///
/// Features:
/// - Reuses canonical [TodayTask] model and [todayTasksProvider].
/// - Displays actual task title, description, work date, human-readable deadline, and assignment context.
/// - Status and Priority UI removed per global Task UI cleanup.
/// - Role-aware:
///   - Admin personal task: Edit, Delete, Mark as Complete / Incomplete.
///   - Admin viewing employee task: Edit, Delete (no complete/incomplete actions).
///   - Employee viewing assigned task: Direct Mark as Complete / Incomplete (no edit/delete/reassign).
/// - Impersonation-aware: respects effective employee view role.
Future<void> showTaskDetailsDialog(BuildContext context, TodayTask task) async {
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, __) => TaskDetailsDialog(task: task),
    transitionBuilder: (ctx, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class TaskDetailsDialog extends ConsumerWidget {
  final TodayTask task;

  const TaskDetailsDialog({super.key, required this.task});

  String _formatDeadline(TodayTask task) {
    if (task.isCompleted) return 'Completed';
    if (task.dueDate == null) return 'No deadline set';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final dueDay = DateTime(task.dueDate!.year, task.dueDate!.month, task.dueDate!.day);

    String timeStr = '';
    if (task.dueTime != null && task.dueTime!.isNotEmpty) {
      try {
        final parts = task.dueTime!.split(':');
        final hour = int.parse(parts[0]);
        final min = int.parse(parts[1]);
        final tod = TimeOfDay(hour: hour, minute: min);
        final period = tod.period == DayPeriod.am ? 'AM' : 'PM';
        final formattedHour = tod.hourOfPeriod == 0 ? 12 : tod.hourOfPeriod;
        timeStr = ' • $formattedHour:${min.toString().padLeft(2, '0')} $period';
      } catch (_) {
        timeStr = ' • ${task.dueTime}';
      }
    }

    if (task.isOverdue) {
      return 'Overdue$timeStr';
    } else if (dueDay.isAtSameMomentAs(today)) {
      return 'Due Today$timeStr';
    } else if (dueDay.isAtSameMomentAs(tomorrow)) {
      return 'Due Tomorrow$timeStr';
    } else {
      return 'Due ${DateFormat('MMM d, yyyy').format(task.dueDate!)}$timeStr';
    }
  }

  Future<void> _handleDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDeleteConfirmationDialog(
      context,
      title: 'Delete Task?',
      message: 'Are you sure you want to delete "${task.title}"?',
      confirmLabel: 'Delete',
      cancelLabel: 'Cancel',
    );

    if (confirmed == true && context.mounted) {
      Navigator.of(context).pop();
      ref.read(todayTasksProvider.notifier).deleteTask(task.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Impersonation & Effective User Resolution
    final impersonation = ref.watch(impersonationProvider);
    final currentUser = ref.watch(currentUserProvider).value;

    final isImpersonating = impersonation.isImpersonating;
    final currentEmployeeId = isImpersonating
        ? (impersonation.impersonatedEmployeeId ?? '')
        : (currentUser?.employeeId ?? currentUser?.uid ?? '');

    final isAdmin = isImpersonating
        ? false
        : (currentUser?.role ?? '').toUpperCase() == 'ADMIN';

    // Role-aware permission resolution
    final isEmployeeAssignedTask = (task.assignedTo != null &&
            task.assignedTo!.isNotEmpty &&
            task.assignedTo != currentEmployeeId) ||
        (task.taskType == 'Employee' && task.assignedTo != currentEmployeeId);

    final isAssignedByAdmin = task.assignedAt != null || task.isAdminAssigned(currentEmployeeId);
    final isEmployeePersonal = !isAssignedByAdmin && (task.isSelfCreated(currentEmployeeId) || !isAdmin);
    final isAssignedToCurrentEmployee = task.assignedTo == currentEmployeeId ||
        (task.assignedTo == null && !isAdmin);

    // Permissions logic
    // 1. Completion / Status Toggle:
    //    - Admin personal task: canToggle=true
    //    - Admin viewing employee-assigned task: canToggle=false (Admin cannot complete employee tasks)
    //    - Employee viewing assigned task: canToggle=true
    //    - Employee personal task: canToggle=true
    final canToggle = isAdmin
        ? !isEmployeeAssignedTask
        : (isEmployeePersonal || isAssignedToCurrentEmployee);

    final canEdit = isAdmin || isEmployeePersonal;
    final canDelete = isAdmin || isEmployeePersonal;

    final isCompleted = task.isCompleted;

    final workDateStr = task.taskDate != null
        ? DateFormat('MMM d, yyyy').format(task.taskDate!)
        : 'Today';

    final deadlineStr = _formatDeadline(task);

    // Creator / Assigned By string
    final assignedByStr = task.createdBy != null && task.createdBy!.isNotEmpty
        ? (task.createdBy == currentEmployeeId ? 'You' : task.createdBy!)
        : 'Admin';

    return Dialog(
      backgroundColor: isDark ? AppColors.cardDark : AppColors.cardLight,
      elevation: 12,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 480,
          maxHeight: 640,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header Row (Title & Close Button) ───────────────────────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      task.title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Close',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    icon: Icon(
                      LucideIcons.x,
                      size: 18,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // ── Description Section ─────────────────────────────────────────
              Text(
                'Description',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                  color: isDark ? Colors.white54 : Colors.black45,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.03)
                      : Colors.black.withValues(alpha: 0.02),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : Colors.black.withValues(alpha: 0.04),
                  ),
                ),
                child: Text(
                  task.description.isNotEmpty
                      ? task.description
                      : 'No additional description provided.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // ── Metadata Key-Value Table ───────────────────────────────────
              // For Employee viewing assigned task: show Assigned By
              if (!isAdmin || isEmployeeAssignedTask) ...[
                if (!isAdmin)
                  _buildMetaRow(
                    isDark: isDark,
                    label: 'Assigned By',
                    value: assignedByStr,
                    icon: LucideIcons.user,
                  ),
                if (isAdmin && task.assignedTo != null && task.assignedTo != currentEmployeeId)
                  _buildMetaRow(
                    isDark: isDark,
                    label: 'Assigned To',
                    value: task.assignedEmployeeName.isNotEmpty
                        ? task.assignedEmployeeName
                        : task.assignedTo!,
                    icon: LucideIcons.userCheck,
                  ),
              ] else ...[
                _buildMetaRow(
                  isDark: isDark,
                  label: 'Assignment',
                  value: 'Personal task',
                  icon: LucideIcons.user,
                ),
              ],
              _buildMetaRow(
                isDark: isDark,
                label: 'Work Date',
                value: workDateStr,
                icon: LucideIcons.calendar,
              ),
              _buildMetaRow(
                isDark: isDark,
                label: 'Deadline',
                value: deadlineStr,
                icon: LucideIcons.clock,
                valueColor: task.isOverdue && !isCompleted ? const Color(0xFFEF4444) : null,
              ),

              const SizedBox(height: 22),

              // ── Action Buttons Footer ───────────────────────────────────────
              if (!canEdit && !canDelete)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      Navigator.of(context).pop();
                      await ref.read(todayTasksProvider.notifier).toggleTaskStatus(task.id);
                    },
                    icon: Icon(
                      isCompleted ? LucideIcons.rotateCcw : LucideIcons.check,
                      size: 15,
                    ),
                    label: Text(
                      isCompleted ? 'Mark as Incomplete' : 'Mark as Complete',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                      side: BorderSide(
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                        width: 1.0,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    ),
                  ),
                )
              else
                Row(
                  children: [
                    if (canEdit) ...[
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          showAddTodayTaskDialog(context, editTask: task);
                        },
                        icon: const Icon(LucideIcons.edit2, size: 13),
                        label: const Text('Edit', style: TextStyle(fontSize: 12)),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                          side: BorderSide(
                            color: isDark ? Colors.white70 : const Color(0xFF475569),
                            width: 1.0,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (canDelete) ...[
                      IconButton(
                        onPressed: () => _handleDelete(context, ref),
                        tooltip: 'Delete Task',
                        icon: const Icon(LucideIcons.trash2, size: 15, color: Color(0xFFEF4444)),
                        style: IconButton.styleFrom(
                          padding: const EdgeInsets.all(8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                            side: BorderSide(
                              color: isDark ? Colors.white70 : const Color(0xFF475569),
                              width: 1.0,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],

                    if (canToggle) ...[
                      const Spacer(),

                      // Primary Direct Toggle Button (Mark as Complete / Incomplete)
                      ElevatedButton.icon(
                        onPressed: () async {
                          Navigator.of(context).pop();
                          await ref.read(todayTasksProvider.notifier).toggleTaskStatus(task.id);
                        },
                        icon: Icon(
                          isCompleted ? LucideIcons.rotateCcw : LucideIcons.check,
                          size: 15,
                        ),
                        label: Text(
                          isCompleted ? 'Mark as Incomplete' : 'Mark as Complete',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                          side: BorderSide(
                            color: isDark ? Colors.white70 : const Color(0xFF475569),
                            width: 1.0,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                      ),
                    ],
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetaRow({
    required bool isDark,
    required String label,
    required String value,
    required IconData icon,
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.5),
      child: Row(
        children: [
          Icon(icon, size: 13, color: isDark ? Colors.white38 : Colors.black38),
          const SizedBox(width: 8),
          SizedBox(
            width: 95,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white54 : const Color(0xFF64748B),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: valueColor ?? (isDark ? Colors.white : const Color(0xFF1E293B)),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
