import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../models/today_task_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/impersonation_provider.dart';
import '../../providers/today_tasks_provider.dart';
import '../../theme/app_motion.dart';
import '../../widgets/dashboard/dialogs/task_details_dialog.dart';
import 'task_checkbox.dart';

/// Canonical task row item for ApexDesk Today's Tasks.
///
/// Design:
/// ┌────────────────────────────────────────────┐
/// │  ☐   Task Title                            │
/// │      Assignment Context                    │
/// │      Assignment / Creation Time            │
/// └────────────────────────────────────────────┘
///
/// Interaction Rules:
/// - Clicking checkbox: toggles task completion only (does NOT open TaskDetailsDialog).
/// - Clicking task title: toggles task completion where permitted (does NOT open TaskDetailsDialog).
/// - Clicking blank row area / metadata: opens TaskDetailsDialog.
/// - Role & Impersonation Aware:
///   - Admin personal task: can complete.
///   - Admin viewing employee-assigned task: cannot complete (title & checkbox untoggleable).
///   - Employee viewing assigned task: can complete directly.
///   - When Admin enters Employee View: employee permissions strictly apply.
class TaskRowItem extends ConsumerStatefulWidget {
  final TodayTask task;
  final bool isDark;
  final bool isMobile;
  final bool isEmployeeView;

  const TaskRowItem({
    super.key,
    required this.task,
    required this.isDark,
    this.isMobile = false,
    this.isEmployeeView = false,
  });

  @override
  ConsumerState<TaskRowItem> createState() => _TaskRowItemState();
}

class _TaskRowItemState extends ConsumerState<TaskRowItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final isDark = widget.isDark;
    final isCompleted = task.isCompleted;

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

    final isEmployeeContext = widget.isEmployeeView || isImpersonating || !isAdmin;
    final effectiveIsAdmin = !isEmployeeContext && isAdmin;

    // A task is Admin-assigned if assignedAt is stamped or delegated by Admin
    final isAssignedByAdmin = task.assignedAt != null || task.isAdminAssigned(currentEmployeeId);
    final isEmployeePersonal = !isAssignedByAdmin && (task.isSelfCreated(currentEmployeeId) || isEmployeeContext || task.isPersonalTask);

    // A task is delegated/assigned to an employee if assignedTo is set to another user, or taskType is Employee
    final isEmployeeAssignedTask = (task.assignedTo != null &&
            task.assignedTo!.isNotEmpty &&
            task.assignedTo != currentEmployeeId) ||
        (task.taskType == 'Employee' && task.assignedTo != currentEmployeeId && task.assignedAt != null);

    final isAssignedToCurrentEmployee = task.assignedTo == currentEmployeeId ||
        (task.assignedTo == null && isEmployeeContext);

    // Completion / Status Toggle permission:
    // - Admin personal task: canToggle=true
    // - Admin viewing employee-assigned task: canToggle=false (Admin cannot complete employee tasks)
    // - Employee viewing assigned task: canToggle=true
    // - Employee personal task: canToggle=true
    final canToggle = effectiveIsAdmin
        ? !isEmployeeAssignedTask
        : (isEmployeePersonal || isAssignedToCurrentEmployee);

    final titleColor = isCompleted
        ? (isDark ? Colors.white60 : const Color(0xFF64748B))
        : (isDark ? Colors.white : const Color(0xFF1E293B));

    final metaColor = isDark ? Colors.white54 : const Color(0xFF64748B);

    // ── Build Assignment Context & Time String ──────────────────────────────
    // Format: 'Personal Task · 10:35 AM' or 'Assigned to · Name · 10:35 AM'
    // Separator: subtle middle dot '·' (U+00B7)
    const sep = ' \u00B7 ';
    final String metadataText;

    if (effectiveIsAdmin) {
      if (isEmployeeAssignedTask) {
        // ADMIN — EMPLOYEE ASSIGNED TASK
        final empName = task.assignedEmployeeName.isNotEmpty
            ? task.assignedEmployeeName
            : (task.assignedTo ?? 'Employee');
        final timeStr = DateFormat('h:mm a').format((task.assignedAt ?? task.createdAt).toLocal());
        metadataText = 'Assigned to$sep$empName$sep$timeStr';
      } else {
        // ADMIN — PERSONAL TASK
        final timeStr = DateFormat('h:mm a').format(task.createdAt.toLocal());
        metadataText = 'Personal Task$sep$timeStr';
      }
    } else {
      if (isAssignedByAdmin && task.assignedTo == currentEmployeeId && !isEmployeePersonal) {
        // EMPLOYEE — ASSIGNED TASK
        final creatorName = task.createdBy != null && task.createdBy!.isNotEmpty
            ? task.createdBy!
            : 'Admin';
        final timeStr = DateFormat('h:mm a').format((task.assignedAt ?? task.createdAt).toLocal());
        metadataText = 'Assigned by$sep$creatorName$sep$timeStr';
      } else {
        // EMPLOYEE — PERSONAL TASK
        final timeStr = DateFormat('h:mm a').format(task.createdAt.toLocal());
        metadataText = 'Personal Task$sep$timeStr';
      }
    }

    return MouseRegion(
      opaque: true,
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (mounted && !_isHovered) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (mounted && _isHovered) setState(() => _isHovered = false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showTaskDetailsDialog(context, task),
        child: AnimatedContainer(
          duration: AppMotion.hover,
          curve: AppMotion.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          decoration: BoxDecoration(
            color: _isHovered
                ? (isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.025))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.08 : 0.02),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── 1. Checkbox Control (Clicking toggles completion only) ──
              TaskCheckbox(
                isCompleted: isCompleted,
                isDark: isDark,
                alignment: Alignment.topCenter,
                onToggle: canToggle
                    ? () {
                        ref.read(todayTasksProvider.notifier).toggleTaskStatus(task.id);
                      }
                    : null,
              ),

              const SizedBox(width: 4),

              // ── 2. Content Zone: Title + Assignment Context ─────────────
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Task Title: Clicking title toggles completion if permitted
                      canToggle
                          ? GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                ref
                                    .read(todayTasksProvider.notifier)
                                    .toggleTaskStatus(task.id);
                              },
                              child: AnimatedDefaultTextStyle(
                                duration: AppMotion.hover,
                                curve: AppMotion.easeOut,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isCompleted
                                      ? FontWeight.w400
                                      : FontWeight.w500,
                                  color: titleColor,
                                  decoration: isCompleted
                                      ? TextDecoration.lineThrough
                                      : TextDecoration.none,
                                  decorationColor: isCompleted
                                      ? (isDark
                                          ? Colors.white38
                                          : const Color(0xFF94A3B8))
                                      : null,
                                ),
                                child: Text(
                                  task.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                          : AnimatedDefaultTextStyle(
                              duration: AppMotion.hover,
                              curve: AppMotion.easeOut,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isCompleted
                                    ? FontWeight.w400
                                    : FontWeight.w500,
                                color: titleColor,
                                decoration: isCompleted
                                    ? TextDecoration.lineThrough
                                    : TextDecoration.none,
                                decorationColor: isCompleted
                                    ? (isDark
                                        ? Colors.white38
                                        : const Color(0xFF94A3B8))
                                    : null,
                              ),
                              child: Text(
                                task.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),

                      const SizedBox(height: 2),

                      // Assignment / Personal Context Metadata
                      Text(
                        metadataText,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w400,
                          color: metaColor,
                          height: 1.25,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
