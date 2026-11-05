import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/task_model.dart';

import '../../providers/auth_provider.dart';
import '../../providers/task_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/glass_styles.dart';
import '../../animations/fade_slide_transition.dart';
import '../../animations/hover_scale_wrapper.dart';
import 'package:project_office/utils/workspace_utils.dart';

class EmployeeTasksScreen extends ConsumerStatefulWidget {
  const EmployeeTasksScreen({super.key});

  @override
  ConsumerState<EmployeeTasksScreen> createState() =>
      _EmployeeTasksScreenState();
}

class _EmployeeTasksScreenState extends ConsumerState<EmployeeTasksScreen> {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentUser = ref.watch(currentUserProvider).value;
    final employeeName = currentUser?.name ?? 'Employee';

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: _buildKanbanBoard(context, employeeName, isDark),
    );
  }

  Widget _buildKanbanBoard(
    BuildContext context,
    String employeeName,
    bool isDark,
  ) {
    final tasksAsync = ref.watch(employeeTasksByNameProvider(employeeName));

    return Padding(
      padding: const EdgeInsets.all(32.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FadeSlideTransition(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "My Tasks",
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? Colors.white
                                : AppColors.textPrimaryLight,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "Drag & drop tasks across columns to update progress.",
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
                HoverScaleWrapper(
                  scaleOffset: 0.05,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                        width: 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.listFilter,
                          size: 16,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          "Filter",
                          style: TextStyle(
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),

          Expanded(
            child: tasksAsync.when(
              data: (tasks) {
                final pendingTasks = tasks
                    .where((t) => t.status == 'Pending')
                    .toList();
                final inProgressTasks = tasks
                    .where((t) => t.status == 'In Progress')
                    .toList();
                final reviewTasks = tasks
                    .where((t) => t.status == 'Review')
                    .toList();
                final reworkTasks = tasks
                    .where((t) => t.status == 'Rework')
                    .toList();
                final completedTasks = tasks
                    .where((t) => t.status == 'Completed')
                    .toList();

                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildKanbanColumn(
                        context,
                        "Pending",
                        pendingTasks,
                        AppColors.warning,
                        isDark,
                      ),
                      _buildKanbanColumn(
                        context,
                        "In Progress",
                        inProgressTasks,
                        AppColors.info,
                        isDark,
                      ),
                      _buildKanbanColumn(
                        context,
                        "Review",
                        reviewTasks,
                        AppColors.primary,
                        isDark,
                      ),
                      // ── NEW: Rework column ──
                      _buildKanbanColumn(
                        context,
                        "Rework",
                        reworkTasks,
                        const Color(0xFFF59E0B), // Warning amber
                        isDark,
                        isReworkColumn: true,
                      ),
                      _buildKanbanColumn(
                        context,
                        "Completed",
                        completedTasks,
                        AppColors.success,
                        isDark,
                      ),
                    ],
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text("Error: $err")),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKanbanColumn(
    BuildContext context,
    String title,
    List<TaskModel> tasks,
    Color accentColor,
    bool isDark, {
    bool isReworkColumn = false,
  }) {
    return SizedBox(
      width: 320,
      child: FadeSlideTransition(
        delay: const Duration(milliseconds: 200),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: GlassStyles.containerDecoration(context).copyWith(
            color: isDark
                ? AppColors.surfaceDark.withValues(alpha: 0.5)
                : AppColors.backgroundLight.withValues(alpha: 0.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: accentColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: isDark
                              ? Colors.white
                              : AppColors.textPrimaryLight,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      "${tasks.length}",
                      style: TextStyle(
                        color: accentColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 16),
              Expanded(
                child: ListView.builder(
                  itemCount: tasks.length,
                  itemBuilder: (context, index) {
                    final task = tasks[index];
                    if (isReworkColumn) {
                      // Rework cards show confirmation dialog on tap
                      return GestureDetector(
                        onTap: () => _showReworkConfirmDialog(context, task),
                        child: _buildTaskCard(
                          context,
                          task,
                          isDark,
                          overrideColor: const Color(0xFFF59E0B),
                        ),
                      );
                    }
                    return _buildTaskCard(context, task, isDark);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTaskCard(
    BuildContext context,
    TaskModel task,
    bool isDark, {
    Color? overrideColor,
  }) {
    final isOverdue =
        task.dueDate != null &&
        task.dueDate!.isBefore(DateTime.now()) &&
        task.status != 'Completed';

    return InkWell(
      onTap: () => _showTaskDetailsDialog(context, task),
      child: HoverScaleWrapper(
        scaleOffset: 0.02,
        child: Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? AppColors.cardDark : AppColors.cardLight,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: overrideColor != null
                  ? overrideColor.withValues(alpha: 0.3)
                  : (isDark ? Colors.white12 : Colors.black12),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isOverdue
                          ? AppColors.error.withValues(alpha: 0.1)
                          : AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isOverdue ? "Overdue" : "${task.priority} Priority",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isOverdue ? AppColors.error : AppColors.primary,
                      ),
                    ),
                  ),
                  Icon(
                    LucideIcons.moreHorizontal,
                    size: 16,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                task.title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                task.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        LucideIcons.calendarClock,
                        size: 14,
                        color: isOverdue ? AppColors.error : Colors.grey,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        task.dueDate != null
                            ? DateFormat('MMM dd').format(task.dueDate!)
                            : "No Due Date",
                        style: TextStyle(
                          fontSize: 12,
                          color: isOverdue ? AppColors.error : Colors.grey,
                          fontWeight: isOverdue
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                  // No inline action buttons; actions are handled in the task details dialog.
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _updateStatus(String taskId, String newStatus) async {
    try {
      await ref.read(taskServiceProvider).confirmTask(taskId, newStatus, '');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("Task moved to $newStatus")));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("Failed to update status: $e")));
      }
    }
  }

  void _showReworkConfirmDialog(BuildContext context, TaskModel task) {
    showWorkspaceDialog(
      context: context,
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text('Rework Required'),
          content: const Text(
            'Do you want to move this task back to progress?',
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: isDark ? Colors.white70 : const Color(0xFF475569),
                side: BorderSide(
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                  width: 1.0,
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              ),
              child: const Text('Cancel'),
            ),
            OutlinedButton(
              onPressed: () async {
                final nav = Navigator.of(context);
                await _updateStatus(task.id, 'In Progress');
                if (mounted) nav.pop();
              },
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                side: BorderSide(
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                  width: 1.0,
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              ),
              child: const Text('Yes'),
            ),
          ],
        );
      },
    );
  }

  void _showTaskDetailsDialog(BuildContext context, TaskModel task) {
    final progressController = TextEditingController();
    showWorkspaceDialog(
      context: context,
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(task.title),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Description: ${task.description}'),
                const SizedBox(height: 8),
                Text('Priority: ${task.priority}'),
                const SizedBox(height: 8),
                Text(
                  'Due Date: ${task.dueDate != null ? DateFormat('MMM dd').format(task.dueDate!) : 'No Due Date'}',
                ),
                const SizedBox(height: 8),
                Text('Assigned By: ${task.assignedBy}'),
                const SizedBox(height: 8),
                Text('Current Status: ${task.status}'),
                const SizedBox(height: 16),
                if (task.status == 'Pending') ...[
                  OutlinedButton(
                    onPressed: () async {
                      await _updateStatus(task.id, 'In Progress');
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                      side: BorderSide(
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                        width: 1.0,
                      ),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    ),
                    child: const Text('Start Task'),
                  ),
                ] else if (task.status == 'In Progress') ...[
                  TextField(
                    controller: progressController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'Enter progress notes (optional)',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () async {
                      final nav = Navigator.of(context);
                      await _updateStatus(task.id, 'Review');
                      if (mounted) nav.pop();
                    },
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                      side: BorderSide(
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                        width: 1.0,
                      ),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    ),
                    child: const Text('Submit For Review'),
                  ),
                ] else if (task.status == 'Rework') ...[
                  OutlinedButton(
                    onPressed: () async {
                      final nav = Navigator.of(context);
                      await _updateStatus(task.id, 'In Progress');
                      if (mounted) nav.pop();
                    },
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                      side: BorderSide(
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                        width: 1.0,
                      ),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    ),
                    child: const Text('Accept Rework (Move to In Progress)'),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: isDark ? Colors.white70 : const Color(0xFF475569),
                side: BorderSide(
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                  width: 1.0,
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              ),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }
}
