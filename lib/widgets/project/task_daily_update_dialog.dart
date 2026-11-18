import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../models/task_daily_update_model.dart';
import '../../models/today_task_model.dart';
import '../../providers/project_task_provider.dart';
import '../../providers/today_tasks_provider.dart';
import '../../services/task_service.dart';
import '../../theme/app_colors.dart';
import '../premium/toast_service.dart';
import '../dashboard/dialogs/add_today_task_dialog.dart';

class TaskDailyUpdateDialog extends ConsumerStatefulWidget {
  final int taskId;
  final String taskTitle;
  final String initialStatus;
  final int initialProgress;
  final int daysTaken;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final bool canPostUpdate;
  final VoidCallback? onUpdated;

  const TaskDailyUpdateDialog({
    super.key,
    required this.taskId,
    required this.taskTitle,
    required this.initialStatus,
    this.initialProgress = 0,
    this.daysTaken = 0,
    this.startedAt,
    this.completedAt,
    this.canPostUpdate = true,
    this.onUpdated,
  });

  static Future<void> show(
    BuildContext context, {
    required int taskId,
    required String taskTitle,
    required String initialStatus,
    int initialProgress = 0,
    int daysTaken = 0,
    DateTime? startedAt,
    DateTime? completedAt,
    bool canPostUpdate = true,
    VoidCallback? onUpdated,
  }) {
    return showDialog(
      context: context,
      builder: (_) => TaskDailyUpdateDialog(
        taskId: taskId,
        taskTitle: taskTitle,
        initialStatus: initialStatus,
        initialProgress: initialProgress,
        daysTaken: daysTaken,
        startedAt: startedAt,
        completedAt: completedAt,
        canPostUpdate: canPostUpdate,
        onUpdated: onUpdated,
      ),
    );
  }

  @override
  ConsumerState<TaskDailyUpdateDialog> createState() =>
      _TaskDailyUpdateDialogState();
}

class _TaskDailyUpdateDialogState extends ConsumerState<TaskDailyUpdateDialog> {
  final _summaryCtrl = TextEditingController();
  final _blockersCtrl = TextEditingController();
  final _hoursCtrl = TextEditingController(text: '2.0');
  late double _progress;
  late String _statusAfter;
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _error;
  List<TaskDailyUpdateModel> _updates = const [];

  @override
  void initState() {
    super.initState();
    _progress = widget.initialProgress.toDouble().clamp(0, 100);
    _statusAfter = _normalizeStatus(widget.initialStatus);
    _loadUpdates();
  }

  @override
  void dispose() {
    _summaryCtrl.dispose();
    _blockersCtrl.dispose();
    _hoursCtrl.dispose();
    super.dispose();
  }

  static String _normalizeStatus(String raw) {
    final s = raw.trim().toLowerCase();
    if (s == 'done' || s == 'completed') return 'Done';
    if (s == 'running' || s == 'in progress') return 'In Progress';
    return 'Pending';
  }

  Future<void> _loadUpdates() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final list = await TaskService().getTaskDailyUpdates(widget.taskId);
      if (mounted) {
        setState(() {
          _updates = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _submit() async {
    var summary = _summaryCtrl.text.trim();
    final blockers = _blockersCtrl.text.trim();
    if (summary.isEmpty) {
      if (blockers.isNotEmpty) {
        summary = 'Note: $blockers';
      } else {
        ToastService.warning(
          context,
          'Please enter a work summary or a note before submitting.',
          title: 'Update or Note Required',
          source: 'Tasks',
        );
        return;
      }
    }

    setState(() => _isSubmitting = true);
    try {
      final hours = double.tryParse(_hoursCtrl.text.trim()) ?? 0.0;
      await TaskService().postTaskDailyUpdate(
        taskId: widget.taskId,
        summary: summary,
        blockers: blockers.isNotEmpty ? blockers : null,
        hoursSpent: hours,
        progressPercent: _progress.round(),
        statusAfter: _statusAfter,
      );
      _summaryCtrl.clear();
      _blockersCtrl.clear();
      ref.invalidate(projectTasksProvider);
      ref.invalidate(todayTasksProvider);
      ref.invalidate(allWorkspaceTasksProvider);
      widget.onUpdated?.call();
      await _loadUpdates();
      if (mounted) {
        ToastService.success(
          context,
          'Daily task update submitted and added to timeline!',
          title: 'Update Sent',
          source: 'Tasks',
        );
      }
    } catch (e) {
      if (mounted) {
        ToastService.error(context, e.toString(), title: 'Failed', source: 'Tasks');
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final daysText = widget.daysTaken <= 0
        ? 'Not started'
        : '${widget.daysTaken} ${widget.daysTaken == 1 ? 'Day' : 'Days'}';
    final startedText = widget.startedAt != null
        ? DateFormat('dd MMM yyyy').format(widget.startedAt!)
        : 'Pending start';

    return AlertDialog(
      backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(LucideIcons.clipboardCheck, size: 18, color: AppColors.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.taskTitle,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'Started: $startedText • Total Duration: $daysText',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.of(context).pop();
              final allTasks = ref.read(todayTasksProvider);
              final task = allTasks.cast<TodayTask?>().firstWhere(
                (t) => t?.id == widget.taskId,
                orElse: () => null,
              );
              if (task != null) {
                showAddTodayTaskDialog(context, editTask: task);
              }
            },
            icon: const Icon(LucideIcons.userCheck, size: 13),
            label: const Text('Reassign / Edit', style: TextStyle(fontSize: 11)),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Duration & Progress Header Strip
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    _metricPill(
                      icon: LucideIcons.clock,
                      label: 'Days Taken',
                      value: daysText,
                      color: AppColors.primary,
                      isDark: isDark,
                    ),
                    const SizedBox(width: 16),
                    _metricPill(
                      icon: LucideIcons.trendingUp,
                      label: 'Progress',
                      value: '${_progress.round()}%',
                      color: const Color(0xFF10B981),
                      isDark: isDark,
                    ),
                    const SizedBox(width: 16),
                    _metricPill(
                      icon: LucideIcons.messageSquareText,
                      label: 'Updates',
                      value: '${_updates.length}',
                      color: const Color(0xFFF59E0B),
                      isDark: isDark,
                    ),
                  ],
                ),
              ),

              if (widget.canPostUpdate) ...[
                const SizedBox(height: 16),
                Text(
                  'Send Daily Work Update',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _summaryCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'What did you complete / work on today?',
                    hintText: 'e.g. Built login validation & tested API responses...',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        initialValue: _statusAfter,
                        decoration: const InputDecoration(
                          labelText: 'Task Status',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(value: 'Pending', child: Text('Pending')),
                          DropdownMenuItem(value: 'In Progress', child: Text('In Progress')),
                          DropdownMenuItem(value: 'Done', child: Text('Done / Completed')),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(() {
                              _statusAfter = v;
                              if (v == 'Done') _progress = 100;
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _hoursCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Hours',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(
                      'Progress: ${_progress.round()}%',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    Expanded(
                      child: Slider(
                        value: _progress,
                        min: 0,
                        max: 100,
                        divisions: 20,
                        label: '${_progress.round()}%',
                        onChanged: (v) => setState(() => _progress = v),
                      ),
                    ),
                  ],
                ),
                TextField(
                  controller: _blockersCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Blockers / Notes (optional)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _isSubmitting ? null : _submit,
                    icon: const Icon(LucideIcons.send, size: 14, color: Colors.white),
                    label: Text(
                      _isSubmitting ? 'Submitting...' : 'Send Today\'s Update / Note',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      elevation: 1,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 18),
              Text(
                'Daily Update Timeline',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 8),
              if (_isLoading)
                const LinearProgressIndicator()
              else if (_error != null)
                Text(_error!, style: const TextStyle(fontSize: 12, color: Colors.red))
              else if (_updates.isEmpty)
                Text(
                  'No daily updates submitted for this task yet.',
                  style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54),
                )
              else
                Column(
                  children: _updates.map((u) {
                    final dateStr = DateFormat('dd MMM yyyy').format(u.updateDate);
                    return Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '$dateStr • ${u.employeeName ?? u.employeeId}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                ),
                              ),
                              Text(
                                '${u.progressPercent}% • ${u.hoursSpent.toStringAsFixed(1)}h',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            u.summary,
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white70 : const Color(0xFF334155),
                            ),
                          ),
                          if (u.blockers != null && u.blockers!.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Blocker: ${u.blockers}',
                              style: const TextStyle(fontSize: 11, color: Colors.orange),
                            ),
                          ],
                        ],
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _metricPill({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required bool isDark,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 5),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 10, color: isDark ? Colors.white54 : Colors.black54),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

