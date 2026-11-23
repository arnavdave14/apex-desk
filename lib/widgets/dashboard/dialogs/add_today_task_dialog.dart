import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../models/today_task_model.dart';
import '../../../providers/today_tasks_provider.dart';
import '../../../providers/employees_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/projects_provider.dart';
import '../../../providers/impersonation_provider.dart';
import '../../../repositories/task_repository.dart';
import '../../../theme/app_colors.dart';
import '../../common/apex_action_menu.dart';

// ═══════════════════════════════════════════════════════════════════════════════
//  Public Entry Point
// ═══════════════════════════════════════════════════════════════════════════════

bool _isAddDialogOpen = false;

@visibleForTesting
void resetAddTodayTaskDialogState() {
  _isAddDialogOpen = false;
}

Future<TodayTask?> showAddTodayTaskDialog(
  BuildContext context, {
  TodayTask? editTask,
  bool isEmployeeMode = false,
  String? preselectedEmployeeId,
  String? preselectedEmployeeName,
  int? preselectedProjectId,
}) async {
  if (_isAddDialogOpen) return null;
  _isAddDialogOpen = true;
  try {
    return await showGeneralDialog<TodayTask?>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (ctx, _, __) =>
          RepaintBoundary(
            child: TaskFormDialog(
              editTask: editTask,
              isEmployeeMode: isEmployeeMode,
              preselectedEmployeeId: preselectedEmployeeId,
              preselectedEmployeeName: preselectedEmployeeName,
              preselectedProjectId: preselectedProjectId,
            ),
          ),
      transitionBuilder: (ctx, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  } finally {
    _isAddDialogOpen = false;
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  Dialog Form
// ═══════════════════════════════════════════════════════════════════════════════

class TaskFormDialog extends ConsumerStatefulWidget {
  final TodayTask? editTask;
  final bool isEmployeeMode;
  final String? preselectedEmployeeId;
  final String? preselectedEmployeeName;
  final int? preselectedProjectId;

  const TaskFormDialog({
    super.key,
    this.editTask,
    this.isEmployeeMode = false,
    this.preselectedEmployeeId,
    this.preselectedEmployeeName,
    this.preselectedProjectId,
  });

  @override
  ConsumerState<TaskFormDialog> createState() => _TaskFormDialogState();
}

class _TaskFormDialogState extends ConsumerState<TaskFormDialog> {
  // ── Form ──────────────────────────────────────────────────────────────────
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  // ── Task Fields ───────────────────────────────────────────────────────────
  String _status = 'Pending';
  DateTime? _workDate;

  // ── Admin-Only Assignment ─────────────────────────────────────────────────
  String _assignedEmployeeId = '';
  String _assignedEmployeeName = '';

  // ── Scheduling ────────────────────────────────────────────────────────────
  DateTime? _dueDate;
  TimeOfDay? _dueTime;

  bool _isSaving = false;
  final Map<String, List<TodayTask>> _workDateTasksCache = {};
  bool get _isEditing => widget.editTask != null;

  @override
  void initState() {
    super.initState();
    final t = widget.editTask;
    if (t != null) {
      _titleCtrl.text = t.title;
      _descCtrl.text = t.description;
      _status = t.status;
      _workDate = t.taskDate ?? DateTime.now();
      _assignedEmployeeId = t.assignedTo ?? '';
      _assignedEmployeeName = t.assignedEmployeeName;
      _dueDate = t.dueDate;
      if (t.dueTime != null) {
        final parts = t.dueTime!.split(':');
        if (parts.length == 2) {
          _dueTime = TimeOfDay(
            hour: int.tryParse(parts[0]) ?? 0,
            minute: int.tryParse(parts[1]) ?? 0,
          );
        }
      }
    } else {
      // Default to the date selected in Today's Tasks
      _workDate = ref.read(todayTasksSelectedDateProvider);
      if (widget.preselectedEmployeeId != null && widget.preselectedEmployeeId!.isNotEmpty) {
        _assignedEmployeeId = widget.preselectedEmployeeId!;
        _assignedEmployeeName = widget.preselectedEmployeeName ?? '';
      }
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  // ── Save ──────────────────────────────────────────────────────────────────

  Future<void> _save() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    try {
      final impersonation = ref.read(impersonationProvider);
      final currentUser = ref.read(currentUserProvider).value;
      final isImpersonating = impersonation.isImpersonating;
      final effectiveEmployeeId = isImpersonating
          ? (impersonation.impersonatedEmployeeId ?? '')
          : (currentUser?.employeeId ?? currentUser?.uid ?? '');
      final effectiveEmployeeName = isImpersonating
          ? (impersonation.impersonatedEmployeeName ?? '')
          : (currentUser?.name ?? '');
      final profile = ref.read(profileProvider);
      final userRole = (currentUser?.role ?? '').toUpperCase();
      final userDesig = (currentUser?.designation ?? profile.position).toLowerCase();
      final isAdmin = (userRole == 'ADMIN' || userRole == 'SUPER_ADMIN') && !widget.isEmployeeMode && !isImpersonating;
      final isDeptHead = userRole == 'DEPARTMENT_HEAD' || userDesig.contains('department head') || userDesig.contains('head of');
      final isTeamLead = userRole == 'TEAM_LEAD' || userDesig.contains('team lead') || userDesig.contains('project manager');
      final canAssignToOthers = isAdmin || isDeptHead || isTeamLead;

      // Build combined due datetime
      DateTime? dueDatetime;
      String? dueTimeStr;
      if (_dueDate != null && _dueTime != null) {
        dueDatetime = DateTime(
          _dueDate!.year,
          _dueDate!.month,
          _dueDate!.day,
          _dueTime!.hour,
          _dueTime!.minute,
        );
        dueTimeStr =
            '${_dueTime!.hour.toString().padLeft(2, '0')}:${_dueTime!.minute.toString().padLeft(2, '0')}';
      } else if (_dueDate != null) {
        dueDatetime = _dueDate;
      } else if (_dueTime != null) {
        final baseDate = _workDate ?? DateTime.now();
        dueDatetime = DateTime(
          baseDate.year,
          baseDate.month,
          baseDate.day,
          _dueTime!.hour,
          _dueTime!.minute,
        );
        dueTimeStr =
            '${_dueTime!.hour.toString().padLeft(2, '0')}:${_dueTime!.minute.toString().padLeft(2, '0')}';
      }

      // Role-aware assignment resolution
      final String resolvedTaskType;
      final String? resolvedAssignedTo;
      final String resolvedAssignedName;

      if (!canAssignToOthers) {
        // Regular employee creates/updates only personal tasks for self
        resolvedTaskType = 'Personal';
        resolvedAssignedTo = effectiveEmployeeId.isNotEmpty ? effectiveEmployeeId : null;
        resolvedAssignedName = effectiveEmployeeName;
      } else {
        // Admin, Department Head, or Team Lead: check if delegated to employee or personal
        if (_assignedEmployeeId.isNotEmpty && _assignedEmployeeId != effectiveEmployeeId) {
          resolvedTaskType = 'Employee';
          resolvedAssignedTo = _assignedEmployeeId;
          resolvedAssignedName = _assignedEmployeeName;
        } else if (_assignedEmployeeId == effectiveEmployeeId) {
          resolvedTaskType = 'Personal';
          resolvedAssignedTo = effectiveEmployeeId;
          resolvedAssignedName = effectiveEmployeeName;
        } else {
          resolvedTaskType = 'Personal';
          resolvedAssignedTo = null;
          resolvedAssignedName = '';
        }
      }

      final now = DateTime.now();
      final notifier = ref.read(todayTasksProvider.notifier);

      TodayTask? savedTask;
      if (_isEditing) {
        final bool isAssigningToEmployee = canAssignToOthers && resolvedAssignedTo != null && resolvedAssignedTo.isNotEmpty && resolvedAssignedTo != effectiveEmployeeId;
        final updated = widget.editTask!.copyWith(
          title: _titleCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          status: _status,
          taskType: canAssignToOthers ? resolvedTaskType : widget.editTask!.taskType,
          category: widget.editTask!.category,
          assignedTo: canAssignToOthers ? resolvedAssignedTo : widget.editTask!.assignedTo,
          clearAssignedTo: canAssignToOthers && (resolvedAssignedTo == null || resolvedAssignedTo.isEmpty),
          assignedEmployeeName:
              canAssignToOthers ? resolvedAssignedName : widget.editTask!.assignedEmployeeName,
          clearAssignedEmployeeName: canAssignToOthers && resolvedAssignedName.isEmpty,
          assignedAt: canAssignToOthers
              ? (isAssigningToEmployee ? (widget.editTask!.assignedAt ?? now) : null)
              : widget.editTask!.assignedAt,
          clearAssignedAt: canAssignToOthers && !isAssigningToEmployee,
          taskDate: _workDate,
          dueDate: dueDatetime,
          clearDueDate: dueDatetime == null,
          dueTime: dueTimeStr,
          clearDueTime: dueTimeStr == null,
          updatedAt: now,
        );
        await notifier.updateTask(updated);
        savedTask = updated;
      } else {
        final bool isAssigningToEmployee = canAssignToOthers && resolvedAssignedTo != null && resolvedAssignedTo.isNotEmpty && resolvedAssignedTo != effectiveEmployeeId;
        final newTask = TodayTask(
          id: 0,
          title: _titleCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          priority: 'Medium', // Preserved for backend schema compatibility
          status: 'Pending',
          taskType: resolvedTaskType,
          category: 'General',
          projectId: widget.preselectedProjectId,
          assignedTo: resolvedAssignedTo,
          assignedEmployeeName: resolvedAssignedName,
          assignedAt: isAssigningToEmployee ? now : null,
          createdBy: effectiveEmployeeId.isNotEmpty ? effectiveEmployeeId : null,
          taskDate: _workDate,
          dueDate: dueDatetime,
          dueTime: dueTimeStr,
          createdAt: now,
          updatedAt: now,
        );
        savedTask = await notifier.addTask(newTask);
      }

      if (mounted) Navigator.of(context).pop(savedTask ?? (_isEditing ? widget.editTask : null));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save task: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ── Date Pickers ──────────────────────────────────────────────────────────

  Future<void> _pickWorkDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _workDate ?? DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (picked != null) {
      setState(() => _workDate = picked);
      final key = DateFormat('yyyy-MM-dd').format(picked);
      final dateCache = ref.read(todayTasksProvider.notifier).dateCache;
      if (!dateCache.containsKey(key) && !_workDateTasksCache.containsKey(key)) {
        try {
          final fetched = await TaskRepository.instance.getAllTasks(date: picked);
          if (mounted) {
            setState(() => _workDateTasksCache[key] = fetched);
          }
        } catch (_) {}
      }
    }
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? _workDate ?? DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  Future<void> _pickDueTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _dueTime ?? TimeOfDay.now(),
    );
    if (picked != null) setState(() => _dueTime = picked);
  }

  // ═════════════════════════════════════════════════════════════════════════
  //  Build
  // ═════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final impersonation = ref.watch(impersonationProvider);
    final currentUser = ref.watch(currentUserProvider).value;
    final profile = ref.watch(profileProvider);
    final isImpersonating = impersonation.isImpersonating;
    final userRole = (currentUser?.role ?? '').toUpperCase();
    final userDesig = (currentUser?.designation ?? profile.position).toLowerCase();
    final isAdmin = (userRole == 'ADMIN' || userRole == 'SUPER_ADMIN') && !widget.isEmployeeMode && !isImpersonating;
    final isDeptHead = userRole == 'DEPARTMENT_HEAD' || userDesig.contains('department head') || userDesig.contains('head of');
    final isTeamLead = userRole == 'TEAM_LEAD' || userDesig.contains('team lead') || userDesig.contains('project manager');
    final canAssignToOthers = isAdmin || isDeptHead || isTeamLead;

    return Dialog(
      backgroundColor: isDark ? AppColors.cardDark : AppColors.cardLight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 480,
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: FocusableActionDetector(
          autofocus: false,
          shortcuts: {
            LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.enter):
                const ActivateIntent(),
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _save();
                return null;
              },
            ),
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              _buildHeader(isDark),

              // Scrollable body
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── 1. Role-Aware Assign To ──────────────────────────
                        if (canAssignToOthers) ...[
                          _sectionLabel('ASSIGN TO', isDark),
                          _buildAssignToSelector(isDark),
                          const SizedBox(height: 16),
                        ],

                        // ── 2. Rock Title ────────────────────────────────────
                        _sectionLabel('ROCK TITLE', isDark),
                        TextFormField(
                          controller: _titleCtrl,
                          autofocus: true,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                          decoration: _inputDecoration(
                            hint: 'What is the rock / deliverable to achieve?',
                            isDark: isDark,
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Rock title is required'
                              : null,
                        ),
                        const SizedBox(height: 16),

                        // ── 3. Description ───────────────────────────────────
                        _sectionLabel('DESCRIPTION', isDark),
                        TextFormField(
                          controller: _descCtrl,
                          minLines: 2,
                          maxLines: 3,
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                          decoration: _inputDecoration(
                            hint: 'Add context or notes (optional)',
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // ── 4. Work Date ─────────────────────────────────────
                        _sectionLabel('WORK DATE', isDark),
                        _buildWorkDatePicker(isDark),
                        const SizedBox(height: 16),

                        // ── 5. Deadline Section ──────────────────────────────
                        _sectionLabel('DEADLINE', isDark),
                        _buildDeadlineSection(isDark),


                        const SizedBox(height: 24),

                        // ── 7. Actions ───────────────────────────────────────
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            OutlinedButton(
                              onPressed: _isSaving
                                  ? null
                                  : () => Navigator.of(context).pop(),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                foregroundColor: isDark
                                    ? Colors.white70
                                    : const Color(0xFF475569),
                                side: BorderSide(
                                  color: isDark
                                      ? Colors.white70
                                      : const Color(0xFF475569),
                                  width: 1.0,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24),
                                ),
                              ),
                              child: const Text(
                                'Cancel',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                            const SizedBox(width: 10),
                            OutlinedButton(
                              onPressed: _isSaving ? null : _save,
                              style: OutlinedButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                foregroundColor:
                                    isDark ? Colors.white : const Color(0xFF0F172A),
                                side: BorderSide(
                                  color: isDark
                                      ? Colors.white70
                                      : const Color(0xFF475569),
                                  width: 1.0,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24),
                                ),
                              ),
                              child: _isSaving
                                  ? SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: isDark
                                            ? Colors.white
                                            : const Color(0xFF0F172A),
                                      ),
                                    )
                                  : Text(
                                      _isEditing ? 'Update Rock' : 'Create Rock',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? Colors.white
                                            : const Color(0xFF0F172A),
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Sub-builders ─────────────────────────────────────────────────────────

  Widget _buildHeader(bool isDark) {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            child: Icon(
              _isEditing ? LucideIcons.edit3 : LucideIcons.plus,
              color: const Color(0xFF10B981),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isEditing ? 'Edit Rock' : 'Add Rock',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _isEditing
                      ? 'Update rock details and milestone tracking'
                      : 'Plan company milestones, deliverables, or personal to-dos',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(
              LucideIcons.x,
              size: 18,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
            splashRadius: 20,
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildAssignToSelector(bool isDark) {
    final employees = ref.watch(employeesProvider);
    final activeEmployees = employees
        .where((e) =>
            e.status.toLowerCase() == 'active' &&
            e.role.toLowerCase() != 'admin')
        .toList();

    final currentUser = ref.watch(currentUserProvider).value;
    final profile = ref.watch(profileProvider);
    final userRole = (currentUser?.role ?? '').toUpperCase();
    final userDesig = (currentUser?.designation ?? profile.position).toLowerCase();
    final isAdmin = (userRole == 'ADMIN' || userRole == 'SUPER_ADMIN') && !widget.isEmployeeMode;
    final isDeptHead = userRole == 'DEPARTMENT_HEAD' || userDesig.contains('department head') || userDesig.contains('head of');
    final isTeamLead = userRole == 'TEAM_LEAD' || userDesig.contains('team lead') || userDesig.contains('project manager');

    List<EmployeeModel> assignableEmployees = activeEmployees;
    if (isAdmin) {
      assignableEmployees = activeEmployees;
    } else if (isDeptHead) {
      final myDept = (currentUser?.department ?? profile.department).trim().toLowerCase();
      if (myDept.isNotEmpty) {
        final deptEmps = activeEmployees.where((e) => e.department.trim().toLowerCase() == myDept).toList();
        if (deptEmps.isNotEmpty) {
          assignableEmployees = deptEmps;
        }
      }
    } else if (isTeamLead) {
      if (widget.preselectedProjectId != null) {
        final projects = ref.watch(projectsProvider);
        final proj = projects.where((p) => p.id == widget.preselectedProjectId.toString()).firstOrNull;
        if (proj != null && proj.members.isNotEmpty) {
          final memberIds = proj.members.map((m) => m.employeeId.trim().toLowerCase()).toSet();
          final projEmps = activeEmployees.where((e) =>
            memberIds.contains(e.id.trim().toLowerCase()) ||
            memberIds.contains(e.employeeId.trim().toLowerCase())
          ).toList();
          if (projEmps.isNotEmpty) {
            assignableEmployees = projEmps;
          }
        }
      }
    }

    final selectedDayTasks = ref.watch(todayTasksProvider);
    final activeDateKey = DateFormat('yyyy-MM-dd')
        .format(ref.watch(todayTasksSelectedDateProvider));
    final targetDateKey = _workDate != null
        ? DateFormat('yyyy-MM-dd').format(_workDate!)
        : activeDateKey;
    final dateCache = ref.read(todayTasksProvider.notifier).dateCache;
    final List<TodayTask> tasksForWorkDate = targetDateKey == activeDateKey
        ? selectedDayTasks
        : (dateCache[targetDateKey] ??
            _workDateTasksCache[targetDateKey] ??
            const <TodayTask>[]);

    int countTasksForEmployee(EmployeeModel emp) {
      final empKeys = <String>{
        emp.id.trim().toLowerCase(),
        if (emp.employeeId.trim().isNotEmpty) emp.employeeId.trim().toLowerCase(),
      };
      return tasksForWorkDate.where((t) {
        final assigned = (t.assignedTo ?? '').trim().toLowerCase();
        return assigned.isNotEmpty && empKeys.contains(assigned);
      }).length;
    }

    String formatTaskCount(int count) {
      if (count == 0) return '0 task';
      if (count == 1) return '1 task';
      return '$count tasks';
    }

    final bool isAssigned = _assignedEmployeeId.isNotEmpty;
    final String displayLabel = isAssigned ? _assignedEmployeeName : 'Myself';

    return PopupMenuButton<String>(
      tooltip: 'Assign To',
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      constraints: const BoxConstraints(minWidth: 290, maxWidth: 360),
      shape: apexPopupMenuShape(isDark),
      color: isDark ? const Color(0xFF1E293B) : Colors.white,
      onSelected: (val) {
        setState(() {
          if (val == 'myself') {
            _assignedEmployeeId = '';
            _assignedEmployeeName = '';
          } else {
            final emp = assignableEmployees.firstWhere(
              (e) => e.id == val || e.employeeId == val,
              orElse: () => assignableEmployees.first,
            );
            _assignedEmployeeId =
                emp.employeeId.isNotEmpty ? emp.employeeId : emp.id;
            _assignedEmployeeName = emp.name;
          }
        });
      },
      itemBuilder: (context) {
        return [
          PopupMenuItem<String>(
            value: 'myself',
            padding: EdgeInsets.zero,
            child: ApexMenuHoverTile(
              label: 'Myself',
              subtitle: 'Personal rock',
              isDark: isDark,
              isSelected: !isAssigned,
              leading: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  LucideIcons.user,
                  size: 13,
                  color: Color(0xFF6366F1),
                ),
              ),
              trailing: !isAssigned
                  ? const Icon(LucideIcons.check, size: 16, color: Color(0xFF6366F1))
                  : null,
            ),
          ),
          if (assignableEmployees.isNotEmpty) const PopupMenuDivider(),
          ...assignableEmployees.map((emp) {
            final isThisOne = isAssigned &&
                (_assignedEmployeeId == emp.id ||
                    _assignedEmployeeId == emp.employeeId);
            final initial = emp.name.trim().isNotEmpty
                ? emp.name.trim()[0].toUpperCase()
                : '?';
            final taskCount = countTasksForEmployee(emp);
            final countLabel = formatTaskCount(taskCount);
            final hasTasks = taskCount > 0;
            final badgeColor = hasTasks
                ? const Color(0xFF6366F1)
                : (isDark ? Colors.white54 : const Color(0xFF64748B));
            final badgeBg = hasTasks
                ? const Color(0xFF6366F1).withValues(alpha: isDark ? 0.22 : 0.10)
                : (isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : const Color(0xFFF1F5F9));

            return PopupMenuItem<String>(
              value: emp.id,
              padding: EdgeInsets.zero,
              child: ApexMenuHoverTile(
                label: emp.name,
                subtitle: emp.designation.isNotEmpty ? emp.designation : null,
                isDark: isDark,
                isSelected: isThisOne,
                leading: CircleAvatar(
                  radius: 12,
                  backgroundColor:
                      const Color(0xFF8B5CF6).withValues(alpha: 0.18),
                  child: Text(
                    initial,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF8B5CF6),
                    ),
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        countLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: badgeColor,
                        ),
                      ),
                    ),
                    if (isThisOne) ...[
                      const SizedBox(width: 6),
                      const Icon(
                        LucideIcons.check,
                        size: 16,
                        color: Color(0xFF8B5CF6),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
        ];
      },
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.04)
              : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.1)
                : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          children: [
            if (isAssigned) ...[
              CircleAvatar(
                radius: 11,
                backgroundColor: const Color(0xFF8B5CF6),
                child: Text(
                  _assignedEmployeeName.isNotEmpty
                      ? _assignedEmployeeName[0].toUpperCase()
                      : '?',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  displayLabel,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ] else ...[
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  LucideIcons.user,
                  size: 12,
                  color: Color(0xFF6366F1),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Myself',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
            Icon(
              LucideIcons.chevronDown,
              size: 15,
              color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWorkDatePicker(bool isDark) {
    final now = DateTime.now();
    final d = _workDate ?? now;
    final isToday =
        d.year == now.year && d.month == now.month && d.day == now.day;
    final labelText = isToday
        ? 'Today, ${DateFormat('MMM d').format(d)}'
        : DateFormat('MMM d, yyyy').format(d);

    return InkWell(
      onTap: _pickWorkDate,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.04)
              : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.1)
                : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          children: [
            Icon(
              LucideIcons.calendar,
              size: 15,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                labelText,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeadlineSection(bool isDark) {
    final hasDate = _dueDate != null;
    final hasTime = _dueTime != null;
    final hasAny = hasDate || hasTime;

    final dateStr = hasDate ? DateFormat('MMM d').format(_dueDate!) : 'Date';
    final timeStr = hasTime ? _dueTime!.format(context) : 'Time';

    final isDeadlineBeforeWorkDate = _dueDate != null &&
        _workDate != null &&
        DateTime(_dueDate!.year, _dueDate!.month, _dueDate!.day).isBefore(
          DateTime(_workDate!.year, _workDate!.month, _workDate!.day),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 42,
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.04)
                : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              Icon(
                LucideIcons.clock,
                size: 15,
                color: isDark ? Colors.white54 : const Color(0xFF64748B),
              ),
              const SizedBox(width: 10),
              // Date trigger
              InkWell(
                onTap: _pickDueDate,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    dateStr,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: hasDate ? FontWeight.w600 : FontWeight.w400,
                      color: hasDate
                          ? (isDark ? Colors.white : const Color(0xFF0F172A))
                          : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                    ),
                  ),
                ),
              ),
              Container(
                width: 1,
                height: 16,
                color: isDark ? Colors.white12 : const Color(0xFFCBD5E1),
                margin: const EdgeInsets.symmetric(horizontal: 4),
              ),
              // Time trigger
              InkWell(
                onTap: _pickDueTime,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    timeStr,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: hasTime ? FontWeight.w600 : FontWeight.w400,
                      color: hasTime
                          ? (isDark ? Colors.white : const Color(0xFF0F172A))
                          : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                    ),
                  ),
                ),
              ),
              const Spacer(),
              if (hasAny)
                IconButton(
                  icon: Icon(
                    LucideIcons.x,
                    size: 14,
                    color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                  ),
                  splashRadius: 14,
                  tooltip: 'Clear deadline',
                  onPressed: () => setState(() {
                    _dueDate = null;
                    _dueTime = null;
                  }),
                ),
            ],
          ),
        ),
        if (isDeadlineBeforeWorkDate) ...[
          const SizedBox(height: 6),
          const Row(
            children: [
              Icon(LucideIcons.alertCircle, size: 12, color: Color(0xFFF59E0B)),
              SizedBox(width: 5),
              Text(
                'Deadline is before the planned work date',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFFF59E0B),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _sectionLabel(String label, bool isDark) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
            color: isDark ? Colors.white60 : const Color(0xFF64748B),
          ),
        ),
      );

  InputDecoration _inputDecoration({
    required String hint,
    required bool isDark,
  }) =>
      InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          fontSize: 13,
          color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
        ),
        filled: true,
        fillColor: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : const Color(0xFFF8FAFC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.1)
                : const Color(0xFFE2E8F0),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.1)
                : const Color(0xFFE2E8F0),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(
            color: Color(0xFF10B981),
            width: 1.5,
          ),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        isDense: true,
      );
}
