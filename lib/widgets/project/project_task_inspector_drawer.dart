import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/project_task_model.dart';
import '../../theme/app_colors.dart';

/// Opens a Jira/Linear-style right-side sliding Inspector Drawer for a ProjectTask.
Future<void> showTaskInspectorDrawer({
  required BuildContext context,
  required ProjectTask task,
  String? taskKey,
  required bool isDark,
  bool isAdmin = false,
  String? currentEmployeeName,
  required void Function(String taskId, String newStatus, {String? notes})
      onTaskStatusChanged,
  VoidCallback? onEditTask,
  VoidCallback? onDeleteTask,
  VoidCallback? onApproveTask,
  void Function(ProjectTask task)? onShowReworkModal,
  void Function(ProjectTask task)? onShowSubmitModal,
}) async {
  await showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (ctx, animation, secondaryAnimation) {
      return Align(
        alignment: Alignment.centerRight,
        child: ProjectTaskInspectorDrawer(
          task: task,
          taskKey: taskKey,
          isDark: isDark,
          isAdmin: isAdmin,
          currentEmployeeName: currentEmployeeName,
          onTaskStatusChanged: onTaskStatusChanged,
          onEditTask: onEditTask,
          onDeleteTask: onDeleteTask,
          onApproveTask: onApproveTask,
          onShowReworkModal: onShowReworkModal,
          onShowSubmitModal: onShowSubmitModal,
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      );
    },
  );
}

class ProjectTaskInspectorDrawer extends StatefulWidget {
  final ProjectTask task;
  final String? taskKey;
  final bool isDark;
  final bool isAdmin;
  final String? currentEmployeeName;
  final void Function(String taskId, String newStatus, {String? notes})
      onTaskStatusChanged;
  final VoidCallback? onEditTask;
  final VoidCallback? onDeleteTask;
  final VoidCallback? onApproveTask;
  final void Function(ProjectTask task)? onShowReworkModal;
  final void Function(ProjectTask task)? onShowSubmitModal;

  const ProjectTaskInspectorDrawer({
    super.key,
    required this.task,
    this.taskKey,
    required this.isDark,
    this.isAdmin = false,
    this.currentEmployeeName,
    required this.onTaskStatusChanged,
    this.onEditTask,
    this.onDeleteTask,
    this.onApproveTask,
    this.onShowReworkModal,
    this.onShowSubmitModal,
  });

  @override
  State<ProjectTaskInspectorDrawer> createState() =>
      _ProjectTaskInspectorDrawerState();
}

class _ProjectTaskInspectorDrawerState
    extends State<ProjectTaskInspectorDrawer> {
  List<Map<String, dynamic>> _checklist = [];

  @override
  void initState() {
    super.initState();
    _checklist = _parseChecklist(widget.task.description);
  }

  @override
  void didUpdateWidget(covariant ProjectTaskInspectorDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.task.description != widget.task.description) {
      setState(() {
        _checklist = _parseChecklist(widget.task.description);
      });
    }
  }

  static List<Map<String, dynamic>> _parseChecklist(String rawDescription) {
    if (rawDescription.trim().isEmpty) return [];
    final checklistPattern = RegExp(
      r'###\s*Checklist:?\s*\n((?:[\t ]*[-*]\s*\[[ xX]\]\s*.+\n?)+)',
      caseSensitive: false,
    );
    final match = checklistPattern.firstMatch(rawDescription);
    if (match == null) return [];

    final items = <Map<String, dynamic>>[];
    final lines = match.group(1)!.trim().split('\n');
    for (final line in lines) {
      final itemMatch =
          RegExp(r'^[\t ]*[-*]\s*\[([ xX])\]\s*(.+)$').firstMatch(line);
      if (itemMatch != null) {
        final mark = itemMatch.group(1)!.trim().toLowerCase();
        final title = itemMatch.group(2)!.trim();
        if (title.isNotEmpty) {
          items.add({
            'title': title,
            'done': mark == 'x',
          });
        }
      }
    }
    return items;
  }

  static String _cleanDescription(String rawDescription) {
    if (rawDescription.trim().isEmpty) return '';
    String text = rawDescription;

    final checklistPattern = RegExp(
      r'###\s*Checklist:?\s*\n((?:[\t ]*[-*]\s*\[[ xX]\]\s*.+\n?)+)',
      caseSensitive: false,
    );
    text = text.replaceAll(checklistPattern, '');

    final tagsPattern =
        RegExp(r'(?:^|\n)\s*Tags:\s*(#[^\n]+)', caseSensitive: false);
    text = text.replaceAll(tagsPattern, '');

    return text.trim();
  }

  String _resolveTaskKey() {
    if (widget.taskKey != null && widget.taskKey!.isNotEmpty) {
      return widget.taskKey!;
    }
    final match = RegExp(r'^\[([A-Za-z0-9_\-#]+)\]\s*').firstMatch(widget.task.title);
    if (match != null) return match.group(1)!;
    final prefixMatch = RegExp(r'^([A-Za-z0-9_\-]+-\d+):\s*').firstMatch(widget.task.title);
    if (prefixMatch != null) return prefixMatch.group(1)!;
    return 'TASK-${widget.task.id}';
  }

  String _cleanTitle() {
    final match = RegExp(r'^\[([A-Za-z0-9_\-#]+)\]\s*').firstMatch(widget.task.title);
    if (match != null) return widget.task.title.substring(match.end).trim();
    final prefixMatch = RegExp(r'^([A-Za-z0-9_\-]+-\d+):\s*').firstMatch(widget.task.title);
    if (prefixMatch != null) return widget.task.title.substring(prefixMatch.end).trim();
    return widget.task.title;
  }

  String _inferIssueType(String title) {
    final t = title.toLowerCase();
    if (t.contains('bug') || t.contains('fix') || t.contains('error')) {
      return 'Bug';
    }
    if (t.contains('feat') || t.contains('feature') || t.contains('add')) {
      return 'Feature';
    }
    if (t.contains('story') || t.contains('user')) {
      return 'Story';
    }
    return 'Task';
  }

  Color _issueTypeColor(String type) {
    switch (type) {
      case 'Bug':
        return AppColors.error;
      case 'Feature':
        return const Color(0xFF8B5CF6);
      case 'Story':
        return const Color(0xFF10B981);
      default:
        return AppColors.primary;
    }
  }

  IconData _issueTypeIcon(String type) {
    switch (type) {
      case 'Bug':
        return LucideIcons.bug;
      case 'Feature':
        return LucideIcons.zap;
      case 'Story':
        return LucideIcons.bookOpen;
      default:
        return LucideIcons.checkSquare;
    }
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return AppColors.warning;
      case 'in progress':
      case 'running':
        return AppColors.info;
      case 'review':
      case 'ready for review':
        return AppColors.primary;
      case 'rework':
        return const Color(0xFFF59E0B);
      case 'completed':
      case 'done':
      case 'approved':
        return AppColors.success;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final task = widget.task;
    final type = _inferIssueType(task.title);
    final typeColor = _issueTypeColor(type);
    final statusColor = _statusColor(task.status);
    final assigneeName = task.assignedEmployeeName ??
        (task.assignedTo.isNotEmpty ? task.assignedTo : 'Unassigned');

    final completedChecklist =
        _checklist.where((i) => i['done'] == true).length;
    final progress = _checklist.isNotEmpty
        ? (completedChecklist / _checklist.length)
        : 0.0;

    return Material(
      color: Colors.transparent,
      child: Container(
        width: 480,
        height: double.infinity,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 28,
              offset: const Offset(-6, 0),
            ),
          ],
          border: Border(
            left: BorderSide(
              color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
              width: 1,
            ),
          ),
        ),
        child: Column(
          children: [
            // ─── Header ─────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                    width: 1,
                  ),
                ),
              ),
              child: Row(
                children: [
                  // Issue Key Badge
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isDark ? Colors.white12 : const Color(0xFFCBD5E1),
                      ),
                    ),
                    child: Text(
                      _resolveTaskKey(),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Issue Type Pill
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: typeColor.withValues(alpha: isDark ? 0.2 : 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_issueTypeIcon(type),
                            size: 12, color: typeColor),
                        const SizedBox(width: 4.5),
                        Text(
                          type,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: typeColor,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const Spacer(),

                  if (widget.onEditTask != null) ...[
                    IconButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onEditTask!();
                      },
                      icon: const Icon(LucideIcons.pencil, size: 16),
                      tooltip: 'Edit Task',
                      style: IconButton.styleFrom(
                        padding: const EdgeInsets.all(6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],

                  if (widget.onDeleteTask != null) ...[
                    IconButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onDeleteTask!();
                      },
                      icon: const Icon(LucideIcons.trash2, size: 16, color: AppColors.error),
                      tooltip: 'Delete Task',
                      style: IconButton.styleFrom(
                        padding: const EdgeInsets.all(6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],

                  // Close Button
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 18),
                    tooltip: 'Close Inspector',
                    style: IconButton.styleFrom(
                      padding: const EdgeInsets.all(6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ─── Scrollable Body ─────────────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Task Title
                    SelectableText(
                      _cleanTitle(),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Quick Action & Workflow Bar
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: statusColor
                            .withValues(alpha: isDark ? 0.12 : 0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: statusColor
                              .withValues(alpha: isDark ? 0.3 : 0.2),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: statusColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Status: ${task.status}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: statusColor,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (task.status == 'Pending')
                            ElevatedButton.icon(
                              onPressed: () {
                                widget.onTaskStatusChanged(
                                    task.id, 'In Progress');
                                Navigator.of(context).pop();
                              },
                              icon: Icon(
                                LucideIcons.play,
                                size: 12,
                                color: isDark ? AppColors.primaryLight : AppColors.primary,
                              ),
                              label: Text(
                                'Start Work',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? AppColors.primaryLight : AppColors.primary,
                                ),
                              ),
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
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                minimumSize: Size.zero,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(999)),
                                elevation: 0,
                              ),
                            ),
                          if (task.status == 'In Progress' ||
                              task.status == 'Rework')
                            ElevatedButton.icon(
                              onPressed: () {
                                Navigator.of(context).pop();
                                if (widget.onShowSubmitModal != null) {
                                  widget.onShowSubmitModal!(task);
                                }
                              },
                              icon: Icon(
                                LucideIcons.send,
                                size: 12,
                                color: isDark ? AppColors.primaryLight : AppColors.primary,
                              ),
                              label: Text(
                                'Submit Review',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? AppColors.primaryLight : AppColors.primary,
                                ),
                              ),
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
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                minimumSize: Size.zero,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(999)),
                                elevation: 0,
                              ),
                            ),
                          if (task.status == 'Review' && widget.isAdmin) ...[
                            OutlinedButton(
                              onPressed: () {
                                Navigator.of(context).pop();
                                if (widget.onApproveTask != null) {
                                  widget.onApproveTask!();
                                } else {
                                  widget.onTaskStatusChanged(
                                      task.id, 'Completed');
                                }
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.success,
                                side: const BorderSide(
                                    color: AppColors.success, width: 1),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 5),
                                minimumSize: Size.zero,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6)),
                              ),
                              child: const Text('Approve',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold)),
                            ),
                            const SizedBox(width: 6),
                            OutlinedButton(
                              onPressed: () {
                                Navigator.of(context).pop();
                                if (widget.onShowReworkModal != null) {
                                  widget.onShowReworkModal!(task);
                                }
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFFF59E0B),
                                side: const BorderSide(
                                    color: Color(0xFFF59E0B), width: 1),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 5),
                                minimumSize: Size.zero,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6)),
                              ),
                              child: const Text('Rework',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Admin Rework Alert (If applicable)
                    if (task.rejectionReason != null &&
                        task.rejectionReason!.trim().isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B)
                              .withValues(alpha: isDark ? 0.15 : 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(0xFFF59E0B)
                                .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(LucideIcons.alertTriangle,
                                size: 16, color: Color(0xFFF59E0B)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Admin Rework Feedback:',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFF59E0B),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    task.rejectionReason!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      height: 1.4,
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.9)
                                          : const Color(0xFF451A03),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 20),

                    // Description Section
                    Text(
                      'Description',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color:
                            isDark ? Colors.white60 : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.03)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color:
                              isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Text(
                        _cleanDescription(task.description).isNotEmpty
                            ? _cleanDescription(task.description)
                            : 'No detailed description provided for this task.',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.5,
                          color:
                              isDark ? Colors.white70 : const Color(0xFF334155),
                        ),
                      ),
                    ),

                    const SizedBox(height: 22),

                    // Jira Checklist / Subtasks Section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.checkSquare,
                                  size: 14, color: AppColors.primary),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Subtasks & Acceptance Criteria',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? Colors.white70
                                        : const Color(0xFF334155),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$completedChecklist of ${_checklist.length} done',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: isDark
                                    ? Colors.white54
                                    : const Color(0xFF64748B),
                              ),
                            ),
                            if (widget.onEditTask != null) ...[
                              const SizedBox(width: 8),
                              InkWell(
                                onTap: () {
                                  Navigator.of(context).pop();
                                  widget.onEditTask!();
                                },
                                borderRadius: BorderRadius.circular(4),
                                child: Tooltip(
                                  message: 'Edit Checklist in Task Editor',
                                  child: Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: Icon(
                                      LucideIcons.pencil,
                                      size: 13,
                                      color: isDark
                                          ? Colors.white60
                                          : const Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    if (_checklist.isEmpty) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            vertical: 14, horizontal: 16),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.02)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark
                                ? Colors.white10
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.listTodo,
                              size: 16,
                              color: isDark
                                  ? Colors.white38
                                  : Colors.grey.shade400,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'No subtasks or checklist items added.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: isDark
                                      ? Colors.white54
                                      : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                            if (widget.onEditTask != null)
                              TextButton.icon(
                                onPressed: () {
                                  Navigator.of(context).pop();
                                  widget.onEditTask!();
                                },
                                icon: const Icon(LucideIcons.plus, size: 13),
                                label: const Text('Add Items',
                                    style: TextStyle(fontSize: 11.5)),
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.primary,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  minimumSize: Size.zero,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ] else ...[
                      // Mini Progress Bar
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 5,
                          backgroundColor: isDark
                              ? Colors.white12
                              : const Color(0xFFE2E8F0),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.success),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Checklist Items
                      ..._checklist.map((item) {
                        final done = item['done'] as bool;
                        return InkWell(
                          onTap: () {
                            setState(() {
                              item['done'] = !done;
                            });
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                vertical: 6, horizontal: 4),
                            child: Row(
                              children: [
                                Icon(
                                  done
                                      ? LucideIcons.checkCircle2
                                      : LucideIcons.circle,
                                  size: 16,
                                  color: done
                                      ? AppColors.success
                                      : (isDark
                                          ? Colors.white30
                                          : Colors.grey.shade400),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    item['title'] as String,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      decoration:
                                          done ? TextDecoration.lineThrough : null,
                                      color: done
                                          ? (isDark
                                              ? Colors.white38
                                              : Colors.grey.shade500)
                                          : (isDark
                                              ? Colors.white
                                              : const Color(0xFF1E293B)),
                                    ),
                                  ),
                                ),
                                if (widget.onEditTask != null)
                                  IconButton(
                                    icon: Icon(
                                      LucideIcons.pencil,
                                      size: 12,
                                      color: isDark
                                          ? Colors.white30
                                          : Colors.grey.shade400,
                                    ),
                                    tooltip: 'Edit item in Task Editor',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                        minWidth: 22, minHeight: 22),
                                    splashRadius: 12,
                                    onPressed: () {
                                      Navigator.of(context).pop();
                                      widget.onEditTask!();
                                    },
                                  ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],

                    const SizedBox(height: 22),
                    const Divider(height: 1),
                    const SizedBox(height: 20),

                    // Jira Attributes Grid
                    Text(
                      'Details & Attributes',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color:
                            isDark ? Colors.white60 : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 12),

                    _attributeRow(
                      icon: LucideIcons.user,
                      label: 'Assignee',
                      widget: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 10,
                            backgroundColor:
                                AppColors.primary.withValues(alpha: 0.2),
                            child: Text(
                              assigneeName.isNotEmpty
                                  ? assigneeName[0].toUpperCase()
                                  : '?',
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            assigneeName,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),



                    _attributeRow(
                      icon: LucideIcons.calendar,
                      label: 'Due Date',
                      widget: Text(
                        task.dueDate != null
                            ? DateFormat('d MMM yyyy').format(task.dueDate!)
                            : 'No deadline',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: (task.dueDate != null &&
                                  task.dueDate!.isBefore(DateTime.now()) &&
                                  task.status != 'Completed')
                              ? AppColors.error
                              : (isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A)),
                        ),
                      ),
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),

                    _attributeRow(
                      icon: LucideIcons.clock,
                      label: 'Created At',
                      widget: Text(
                        DateFormat('d MMM yyyy, h:mm a').format(task.createdAt),
                        style: TextStyle(
                          fontSize: 12,
                          color:
                              isDark ? Colors.white60 : const Color(0xFF64748B),
                        ),
                      ),
                      isDark: isDark,
                    ),

                    if (task.githubLink != null &&
                        task.githubLink!.trim().isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _attributeRow(
                        icon: LucideIcons.link,
                        label: 'Reference',
                        widget: SelectableText(
                          task.githubLink!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.primary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                        isDark: isDark,
                      ),
                    ],

                    const SizedBox(height: 30),

                    // Delete Task Button (Admin only)
                    if (widget.isAdmin && widget.onDeleteTask != null) ...[
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            widget.onDeleteTask!();
                          },
                          icon: const Icon(LucideIcons.trash2, size: 14),
                          label: const Text('Delete Task'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.error,
                            side: const BorderSide(color: AppColors.error),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _attributeRow({
    required IconData icon,
    required String label,
    required Widget widget,
    required bool isDark,
  }) {
    return Row(
      children: [
        Icon(icon,
            size: 14, color: isDark ? Colors.white38 : const Color(0xFF94A3B8)),
        const SizedBox(width: 8),
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: widget),
      ],
    );
  }
}
