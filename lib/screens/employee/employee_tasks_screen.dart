import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../animations/fade_slide_transition.dart';
import '../../models/project_task_model.dart';
import '../../models/task_daily_update_model.dart';
import '../../models/task_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/impersonation_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/project_task_provider.dart';
import '../../services/task_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/premium/toast_service.dart';
import '../../widgets/project/task_daily_update_dialog.dart';

class EmployeeTasksScreen extends ConsumerStatefulWidget {
  const EmployeeTasksScreen({super.key});

  @override
  ConsumerState<EmployeeTasksScreen> createState() =>
      _EmployeeTasksScreenState();
}

class _EmployeeTasksScreenState extends ConsumerState<EmployeeTasksScreen> {
  final _slackMsgCtrl = TextEditingController();
  final _slackHoursCtrl = TextEditingController(text: '2.0');
  String? _selectedTaskId;
  double _composerProgress = 50;
  String _composerStatus = 'In Progress';
  bool _isSendingSlack = false;
  bool _isLoadingFeed = true;
  bool _showSlackOnMobile = false;
  List<TaskDailyUpdateModel> _updatesFeed = const [];

  @override
  void initState() {
    super.initState();
    _loadUpdatesFeed();
  }

  @override
  void dispose() {
    _slackMsgCtrl.dispose();
    _slackHoursCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadUpdatesFeed() async {
    if (mounted) setState(() => _isLoadingFeed = true);
    try {
      final list = await TaskService().getMyTaskUpdates();
      if (mounted) {
        setState(() {
          _updatesFeed = list;
          _isLoadingFeed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingFeed = false);
    }
  }

  static String _canonicalColumn(String rawStatus) {
    final s = rawStatus.trim().toLowerCase();
    if (s == 'done' || s == 'completed') return 'Completed';
    if (s == 'in progress' || s == 'running') return 'In Progress';
    if (s == 'review') return 'Review';
    if (s == 'rework' || s == 'rejected') return 'Rework';
    return 'Pending';
  }

  List<ProjectTask> _filterMyTasks(List<ProjectTask> allTasks) {
    final currentUser = ref.read(currentUserProvider).asData?.value;
    final profile = ref.read(profileProvider);
    final impersonation = ref.read(impersonationProvider);

    final targetEmpId = (impersonation.isImpersonating
            ? impersonation.impersonatedEmployeeId
            : (profile.employeeId.isNotEmpty
                ? profile.employeeId
                : currentUser?.uid)) ??
        '';
    final targetName = (impersonation.isImpersonating
            ? impersonation.impersonatedEmployeeName
            : (profile.name.isNotEmpty
                ? profile.name
                : currentUser?.name)) ??
        '';

    return allTasks.where((t) {
      if (targetEmpId.isNotEmpty && t.assignedTo == targetEmpId) return true;
      if (targetName.isNotEmpty &&
          (t.assignedEmployeeName?.toLowerCase() == targetName.toLowerCase() ||
              t.assignedTo.toLowerCase() == targetName.toLowerCase())) {
        return true;
      }
      return t.assignedTo.isEmpty && targetEmpId.isEmpty;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allTasks = ref.watch(projectTasksProvider);
    final myTasks = _filterMyTasks(allTasks);

    if (_selectedTaskId != null && !myTasks.any((t) => t.id == _selectedTaskId)) {
      _selectedTaskId = null;
    }
    if (_selectedTaskId == null && myTasks.isNotEmpty) {
      _selectedTaskId = myTasks.first.id;
    }

    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FadeSlideTransition(
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'My Tasks & Daily Standup',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : AppColors.textPrimaryLight,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Jira-style task board + Slack-style daily updates so Admin & Team stay synced.',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton.icon(
                      onPressed: () => _showCreateTaskDialog(context, isDark),
                      icon: const Icon(LucideIcons.plus, size: 15),
                      label: const Text('New Task', style: TextStyle(fontSize: 12.5)),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Refresh Tasks & Feed',
                      onPressed: () {
                        ref.read(projectTasksProvider.notifier).refresh();
                        _loadUpdatesFeed();
                      },
                      icon: const Icon(LucideIcons.refreshCw, size: 17),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 1060;
                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 7,
                        child: _buildKanbanBoard(context, myTasks, isDark),
                      ),
                      const SizedBox(width: 16),
                      SizedBox(
                        width: 370,
                        child: _buildSlackUpdatesPanel(context, myTasks, isDark),
                      ),
                    ],
                  );
                }
                return Column(
                  children: [
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(
                          value: false,
                          label: Text('Jira Board'),
                          icon: Icon(LucideIcons.kanban, size: 14),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text('#daily-updates'),
                          icon: Icon(LucideIcons.messageSquare, size: 14),
                        ),
                      ],
                      selected: {_showSlackOnMobile},
                      onSelectionChanged: (s) =>
                          setState(() => _showSlackOnMobile = s.first),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: _showSlackOnMobile
                          ? _buildSlackUpdatesPanel(context, myTasks, isDark)
                          : _buildKanbanBoard(context, myTasks, isDark),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKanbanBoard(
    BuildContext context,
    List<ProjectTask> tasks,
    bool isDark,
  ) {
    final pendingTasks =
        tasks.where((t) => _canonicalColumn(t.status) == 'Pending').toList();
    final inProgressTasks =
        tasks.where((t) => _canonicalColumn(t.status) == 'In Progress').toList();
    final reviewTasks =
        tasks.where((t) => _canonicalColumn(t.status) == 'Review').toList();
    final reworkTasks =
        tasks.where((t) => _canonicalColumn(t.status) == 'Rework').toList();
    final completedTasks =
        tasks.where((t) => _canonicalColumn(t.status) == 'Completed').toList();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildKanbanColumn(context, 'Pending', pendingTasks, AppColors.warning, isDark),
          _buildKanbanColumn(context, 'In Progress', inProgressTasks, AppColors.info, isDark),
          _buildKanbanColumn(context, 'Review', reviewTasks, AppColors.primary, isDark),
          _buildKanbanColumn(context, 'Rework', reworkTasks, const Color(0xFFF59E0B), isDark),
          _buildKanbanColumn(context, 'Completed', completedTasks, AppColors.success, isDark),
        ],
      ),
    );
  }

  Widget _buildKanbanColumn(
    BuildContext context,
    String title,
    List<ProjectTask> columnTasks,
    Color accentColor,
    bool isDark,
  ) {
    return Container(
      width: 270,
      margin: const EdgeInsets.only(right: 14),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.black.withValues(alpha: 0.22)
            : Colors.white.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
        ),
      ),
      child: DragTarget<ProjectTask>(
        onAcceptWithDetails: (details) async {
          final task = details.data;
          if (_canonicalColumn(task.status) != title) {
            final apiStatus = title == 'Completed' ? 'Done' : title;
            await ref
                .read(projectTasksProvider.notifier)
                .updateTaskStatus(task.id, apiStatus);
          }
        },
        builder: (context, candidateData, rejectedData) {
          final isHovering = candidateData.isNotEmpty;
          return Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: isHovering
                  ? Border.all(color: accentColor, width: 2)
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                  child: Row(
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
                            title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${columnTasks.length}',
                          style: TextStyle(
                            color: accentColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: columnTasks.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              title == 'Pending'
                                  ? 'No tasks here.\nClick "+ New Task" to add one.'
                                  : 'Drop tasks here',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white38 : Colors.black38,
                              ),
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(10),
                          itemCount: columnTasks.length,
                          itemBuilder: (context, index) =>
                              _buildTaskCard(context, columnTasks[index], isDark),
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTaskCard(
    BuildContext context,
    ProjectTask task,
    bool isDark,
  ) {
    final isOverdue = task.dueDate != null &&
        task.dueDate!.isBefore(DateTime.now()) &&
        !task.isCompleted;
    final tid = int.tryParse(task.id);

    return Draggable<ProjectTask>(
      data: task,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(
          width: 245,
          child: Opacity(
            opacity: 0.9,
            child: _taskCardContent(task, isOverdue, tid, isDark),
          ),
        ),
      ),
      childWhenDragging: Opacity(
        opacity: 0.35,
        child: _taskCardContent(task, isOverdue, tid, isDark),
      ),
      child: InkWell(
        onTap: () {
          if (tid == null) return;
          TaskDailyUpdateDialog.show(
            context,
            taskId: tid,
            taskTitle: task.title,
            initialStatus: task.status,
            initialProgress: task.progressPercent,
            daysTaken: task.daysTaken,
            startedAt: task.startedAt,
            completedAt: task.completedAt,
            canPostUpdate: true,
            onUpdated: _loadUpdatesFeed,
          );
        },
        borderRadius: BorderRadius.circular(14),
        child: _taskCardContent(task, isOverdue, tid, isDark),
      ),
    );
  }

  Widget _taskCardContent(
    ProjectTask task,
    bool isOverdue,
    int? tid,
    bool isDark,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isOverdue
              ? AppColors.error.withValues(alpha: 0.45)
              : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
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
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: (isOverdue ? AppColors.error : AppColors.primary)
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isOverdue ? 'Overdue' : '${task.priority} Priority',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: isOverdue ? AppColors.error : AppColors.primary,
                  ),
                ),
              ),
              if (task.daysTaken > 0)
                Text(
                  '${task.daysTaken}d • ${task.progressPercent}%',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            task.title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (task.description.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              task.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    LucideIcons.calendarClock,
                    size: 13,
                    color: isOverdue ? AppColors.error : Colors.grey,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    task.dueDate != null
                        ? DateFormat('MMM dd').format(task.dueDate!)
                        : 'No Due Date',
                    style: TextStyle(
                      fontSize: 11,
                      color: isOverdue ? AppColors.error : Colors.grey,
                    ),
                  ),
                ],
              ),
              if (tid != null)
                Text(
                  task.updatesCount > 0
                      ? 'Updates (${task.updatesCount})'
                      : 'Send Update',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Slack-Style #daily-updates Panel ───────────────────────────────────────
  Widget _buildSlackUpdatesPanel(
    BuildContext context,
    List<ProjectTask> myTasks,
    bool isDark,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Channel Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                ),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(LucideIcons.hash, size: 15, color: AppColors.primary),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'daily-updates',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Post what you are doing today (visible to Admin)',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Live Feed Messages
          Expanded(
            child: _isLoadingFeed
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : _updatesFeed.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            'No daily updates yet.\nWrite what you are working on below!',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: isDark ? Colors.white54 : Colors.black54,
                            ),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: _updatesFeed.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, idx) {
                          final u = _updatesFeed[idx];
                          final sender = u.employeeName ?? u.employeeId;
                          final dateStr = DateFormat('dd MMM').format(u.updateDate);
                          return Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.04)
                                  : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white10
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 11,
                                      backgroundColor:
                                          AppColors.primary.withValues(alpha: 0.16),
                                      child: Text(
                                        sender.isNotEmpty
                                            ? sender[0].toUpperCase()
                                            : 'E',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        sender,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Text(
                                      dateStr,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                                if (u.taskTitle != null &&
                                    u.taskTitle!.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary
                                          .withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '#${u.taskTitle} • ${u.progressPercent}% • ${u.hoursSpent.toStringAsFixed(1)}h',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 6),
                                Text(
                                  u.summary,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: isDark
                                        ? Colors.white70
                                        : const Color(0xFF1E293B),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),

          // Slack-style Composer
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (myTasks.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: _selectedTaskId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Task',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: myTasks
                        .map((t) => DropdownMenuItem(
                              value: t.id,
                              child: Text(
                                t.title,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() => _selectedTaskId = v),
                  )
                else
                  Text(
                    'Tip: Posting a message below will auto-create a daily task for today.',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: _slackMsgCtrl,
                  maxLines: 2,
                  style: const TextStyle(fontSize: 12.5),
                  decoration: const InputDecoration(
                    hintText: 'Message #daily-updates — What are you working on today?',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    SizedBox(
                      width: 68,
                      child: TextField(
                        controller: _slackHoursCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(fontSize: 12),
                        decoration: const InputDecoration(
                          labelText: 'Hours',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _composerStatus,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Status',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(value: 'In Progress', child: Text('In Progress', style: TextStyle(fontSize: 12))),
                          DropdownMenuItem(value: 'Done', child: Text('Done', style: TextStyle(fontSize: 12))),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(() {
                              _composerStatus = v;
                              if (v == 'Done') _composerProgress = 100;
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: _isSendingSlack ? null : () => _sendSlackUpdate(myTasks),
                      icon: const Icon(LucideIcons.send, size: 13),
                      label: Text(_isSendingSlack ? '...' : 'Send', style: const TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _sendSlackUpdate(List<ProjectTask> myTasks) async {
    final msg = _slackMsgCtrl.text.trim();
    if (msg.isEmpty) {
      ToastService.warning(
        context,
        'Please write what you worked on today.',
        title: 'Message Required',
        source: 'Tasks',
      );
      return;
    }

    setState(() => _isSendingSlack = true);
    try {
      int? taskId = _selectedTaskId != null ? int.tryParse(_selectedTaskId!) : null;

      // If no task exists yet, auto-create a Daily Work Log task for today!
      if (taskId == null) {
        final currentUser = ref.read(currentUserProvider).asData?.value;
        final profile = ref.read(profileProvider);
        final empId = profile.employeeId.isNotEmpty
            ? profile.employeeId
            : (currentUser?.uid ?? '');
        final todayStr = DateFormat('dd MMM yyyy').format(DateTime.now());
        await TaskService().createTask(
          TaskModel(
            id: '',
            title: 'Daily Work — $todayStr',
            description: msg,
            assignedTo: empId,
            assignedToName: profile.name,
            assignedBy: empId,
            status: _composerStatus == 'Done' ? 'Done' : 'In Progress',
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        );
        await ref.read(projectTasksProvider.notifier).refresh();
        final refreshed = _filterMyTasks(ref.read(projectTasksProvider));
        if (refreshed.isNotEmpty) {
          taskId = int.tryParse(refreshed.first.id);
          _selectedTaskId = refreshed.first.id;
        }
      }

      if (taskId != null) {
        final hours = double.tryParse(_slackHoursCtrl.text.trim()) ?? 0.0;
        await TaskService().postTaskDailyUpdate(
          taskId: taskId,
          summary: msg,
          hoursSpent: hours,
          progressPercent: _composerProgress.round(),
          statusAfter: _composerStatus,
        );
      }

      _slackMsgCtrl.clear();
      await ref.read(projectTasksProvider.notifier).refresh();
      await _loadUpdatesFeed();
      if (mounted) {
        ToastService.success(
          context,
          'Update posted to #daily-updates!',
          title: 'Sent',
          source: 'Tasks',
        );
      }
    } catch (e) {
      if (mounted) {
        ToastService.error(context, e.toString(), title: 'Failed', source: 'Tasks');
      }
    } finally {
      if (mounted) setState(() => _isSendingSlack = false);
    }
  }

  Future<void> _showCreateTaskDialog(BuildContext context, bool isDark) async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String priority = 'Medium';
    DateTime? dueDate;
    bool saving = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('New Task', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Task Title *',
                    hintText: 'e.g. Build Leave Balance UI',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: priority,
                        decoration: const InputDecoration(
                          labelText: 'Priority',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(value: 'Low', child: Text('Low')),
                          DropdownMenuItem(value: 'Medium', child: Text('Medium')),
                          DropdownMenuItem(value: 'High', child: Text('High')),
                          DropdownMenuItem(value: 'Urgent', child: Text('Urgent')),
                        ],
                        onChanged: (v) {
                          if (v != null) setDlgState(() => priority = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: dueDate ?? DateTime.now(),
                            firstDate: DateTime.now().subtract(const Duration(days: 7)),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (picked != null) setDlgState(() => dueDate = picked);
                        },
                        icon: const Icon(LucideIcons.calendar, size: 14),
                        label: Text(
                          dueDate != null ? DateFormat('dd MMM').format(dueDate!) : 'Due Date',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (titleCtrl.text.trim().isEmpty) return;
                      setDlgState(() => saving = true);
                      try {
                        final currentUser = ref.read(currentUserProvider).asData?.value;
                        final profile = ref.read(profileProvider);
                        final empId = profile.employeeId.isNotEmpty
                            ? profile.employeeId
                            : (currentUser?.uid ?? '');
                        await TaskService().createTask(
                          TaskModel(
                            id: '',
                            title: titleCtrl.text.trim(),
                            description: descCtrl.text.trim(),
                            assignedTo: empId,
                            assignedToName: profile.name,
                            assignedBy: empId,
                            status: 'Pending',
                            priority: priority,
                            createdAt: DateTime.now(),
                            updatedAt: DateTime.now(),
                            dueDate: dueDate,
                          ),
                        );
                        await ref.read(projectTasksProvider.notifier).refresh();
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          ToastService.success(context, 'Task created successfully', title: 'Task Added');
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          setDlgState(() => saving = false);
                          ToastService.error(context, e.toString().replaceAll('Exception: ', ''), title: 'Failed');
                        }
                      }
                    },
              child: Text(saving ? 'Creating...' : 'Create Task'),
            ),
          ],
        ),
      ),
    );
  }
}
