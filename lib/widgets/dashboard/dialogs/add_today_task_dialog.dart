import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:uuid/uuid.dart';
import '../../../models/today_task_model.dart';
import '../../../providers/today_tasks_provider.dart';
import '../../../providers/employees_provider.dart';
import 'package:project_office/utils/workspace_utils.dart';

// ═══════════════════════════════════════════════════════════════════════════════
//  Public entry point — reused for both Add and Edit
// ═══════════════════════════════════════════════════════════════════════════════

bool _isAddDialogOpen = false;

Future<void> showAddTodayTaskDialog(
  BuildContext context, {
  TodayTask? editTask,
}) async {
  if (_isAddDialogOpen) return;
  _isAddDialogOpen = true;
  try {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (ctx, _, __) => _TaskFormDialog(editTask: editTask),
      transitionBuilder: (ctx, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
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
//  Dialog form
// ═══════════════════════════════════════════════════════════════════════════════

class _TaskFormDialog extends ConsumerStatefulWidget {
  final TodayTask? editTask;
  const _TaskFormDialog({this.editTask});

  @override
  ConsumerState<_TaskFormDialog> createState() => _TaskFormDialogState();
}

class _TaskFormDialogState extends ConsumerState<_TaskFormDialog> {
  // ── Form ──────────────────────────────────────────────────────────────────
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  // ── Task Fields ───────────────────────────────────────────────────────────
  String _priority = 'Medium';
  String _status = 'Pending';
  String _taskType = 'Personal';
  String _category = 'General';
  String _assignedEmployeeId = '';
  String _assignedEmployeeName = '';

  // ── Scheduling ────────────────────────────────────────────────────────────
  DateTime? _dueDate;
  TimeOfDay? _dueTime;

  bool _isSaving = false;
  bool get _isEditing => widget.editTask != null;

  @override
  void initState() {
    super.initState();
    final t = widget.editTask;
    if (t != null) {
      _titleCtrl.text = t.title;
      _descCtrl.text = t.description;
      _priority = t.priority;
      _status = t.status;
      _taskType = t.taskType;
      _category = t.category;
      _assignedEmployeeId = t.assignedEmployeeId;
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
    if (!_formKey.currentState!.validate()) return;
    if (_taskType == 'Employee' && _assignedEmployeeId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select an employee to assign.')),
      );
      return;
    }
    setState(() => _isSaving = true);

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
      final now = DateTime.now();
      dueDatetime = DateTime(
        now.year,
        now.month,
        now.day,
        _dueTime!.hour,
        _dueTime!.minute,
      );
      dueTimeStr =
          '${_dueTime!.hour.toString().padLeft(2, '0')}:${_dueTime!.minute.toString().padLeft(2, '0')}';
    }

    final now = DateTime.now();
    final notifier = ref.read(todayTasksProvider.notifier);

    if (_isEditing) {
      final updated = widget.editTask!.copyWith(
        title: _titleCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        priority: _priority,
        status: _status,
        taskType: _taskType,
        category: _category,
        assignedEmployeeId: _taskType == 'Personal' ? '' : _assignedEmployeeId,
        assignedEmployeeName: _taskType == 'Personal'
            ? ''
            : _assignedEmployeeName,
        dueDate: dueDatetime,
        clearDueDate: dueDatetime == null,
        dueTime: dueTimeStr,
        clearDueTime: dueTimeStr == null,
        updatedAt: now,
      );
      await notifier.updateTask(updated);
    } else {
      final newTask = TodayTask(
        id: 'task_${const Uuid().v4().replaceAll('-', '').substring(0, 8)}',
        title: _titleCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        priority: _priority,
        status: 'Pending',
        taskType: _taskType,
        category: _category,
        assignedEmployeeId: _taskType == 'Personal' ? '' : _assignedEmployeeId,
        assignedEmployeeName: _taskType == 'Personal'
            ? ''
            : _assignedEmployeeName,
        createdBy: 'Admin',
        dueDate: dueDatetime,
        dueTime: dueTimeStr,
        createdAt: now,
        updatedAt: now,
      );
      await notifier.addTask(newTask);
    }

    if (mounted) Navigator.of(context).pop();
  }

  bool _isPickerOpen = false;

  Future<void> _openEmployeePicker() async {
    if (_isPickerOpen) return;
    _isPickerOpen = true;
    try {
      final employees = ref
          .read(employeesProvider)
          .where((e) => e.role == 'Employee')
          .toList();

      final result = await showWorkspaceDialog<EmployeeModel>(
        context: context,
        builder: (ctx) => _EmployeePickerDialog(employees: employees),
      );

      if (result != null) {
        setState(() {
          _assignedEmployeeId = result.id;
          _assignedEmployeeName = result.name;
        });
      }
    } finally {
      _isPickerOpen = false;
    }
  }

  // ── Date / Time Pickers ───────────────────────────────────────────────────

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  Future<void> _pickTime() async {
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

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
        child: FocusableActionDetector(
          autofocus: true,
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
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Task Type ────────────────────────────────────
                        _sectionLabel('Task Type'),
                        _buildTaskTypeSelector(isDark),
                        const SizedBox(height: 16),

                        // ── Employee selector (conditional) ──────────────
                        if (_taskType == 'Employee') ...[
                          _sectionLabel('Assigned Employee *'),
                          _buildEmployeeSelector(isDark),
                          const SizedBox(height: 16),
                        ],

                        // ── Title ────────────────────────────────────────
                        _sectionLabel('Task Title *'),
                        TextFormField(
                          controller: _titleCtrl,
                          autofocus: _taskType == 'Personal',
                          decoration: _inputDecoration(
                            'e.g. Prepare monthly report',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Title is required'
                              : null,
                        ),
                        const SizedBox(height: 16),

                        // ── Description ──────────────────────────────────
                        _sectionLabel('Description'),
                        TextFormField(
                          controller: _descCtrl,
                          maxLines: 2,
                          decoration: _inputDecoration('Optional details…'),
                        ),
                        const SizedBox(height: 16),

                        // ── Category + Priority ──────────────────────────
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _sectionLabel('Category'),
                                  _buildDropdown<String>(
                                    value: _category,
                                    items: TodayTask.categories,
                                    onChanged: (v) =>
                                        setState(() => _category = v!),
                                    icon: LucideIcons.tag,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _sectionLabel('Priority'),
                                  _buildPriorityDropdown(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // ── Status (edit only) ───────────────────────────
                        if (_isEditing) ...[
                          _sectionLabel('Status'),
                          _buildStatusDropdown(),
                          const SizedBox(height: 16),
                        ],

                        // ── Due Date / Time ──────────────────────────────
                        _sectionLabel('Due Date & Time'),
                        Row(
                          children: [
                            Expanded(child: _buildDateButton()),
                            const SizedBox(width: 8),
                            Expanded(child: _buildTimeButton()),
                            if (_dueDate != null || _dueTime != null)
                              IconButton(
                                icon: Icon(
                                  LucideIcons.x,
                                  size: 16,
                                  color: isDark
                                      ? Colors.white38
                                      : Colors.black38,
                                ),
                                tooltip: 'Clear date/time',
                                onPressed: () => setState(() {
                                  _dueDate = null;
                                  _dueTime = null;
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 24),

                        // ── Actions ──────────────────────────────────────
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(),
                              child: const Text('Cancel'),
                            ),
                            const SizedBox(width: 12),
                            FilledButton.icon(
                              onPressed: _isSaving ? null : _save,
                              icon: _isSaving
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Icon(
                                      _isEditing
                                          ? LucideIcons.save
                                          : LucideIcons.checkCircle,
                                      size: 16,
                                    ),
                              label: Text(
                                _isEditing ? 'Update Task' : 'Save Task',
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
      padding: const EdgeInsets.fromLTRB(24, 20, 20, 16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              _isEditing ? LucideIcons.edit2 : LucideIcons.plusCircle,
              color: const Color(0xFF10B981),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _isEditing ? 'Edit Task' : 'Add New Task',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF1E293B),
              ),
            ),
          ),
          IconButton(
            icon: Icon(
              LucideIcons.x,
              size: 18,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildTaskTypeSelector(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: TodayTask.taskTypes.map((type) {
          final isActive = _taskType == type;
          final isEmployee = type == 'Employee';
          return Expanded(
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _taskType = type;
                  if (type == 'Personal') {
                    _assignedEmployeeId = '';
                    _assignedEmployeeName = '';
                  }
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: isActive
                      ? (isDark ? const Color(0xFF1E293B) : Colors.white)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: isActive
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : [],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      isEmployee ? '👥' : '👤',
                      style: const TextStyle(fontSize: 14),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      type,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isActive
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isActive
                            ? (isEmployee
                                  ? const Color(0xFF8B5CF6)
                                  : const Color(0xFF6366F1))
                            : (isDark ? Colors.white54 : Colors.black54),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildEmployeeSelector(bool isDark) {
    final hasEmployee = _assignedEmployeeId.isNotEmpty;
    return GestureDetector(
      onTap: _openEmployeePicker,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          border: Border.all(
            color: hasEmployee
                ? const Color(0xFF8B5CF6).withValues(alpha: 0.5)
                : (isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.black.withValues(alpha: 0.12)),
          ),
          borderRadius: BorderRadius.circular(10),
          color: hasEmployee
              ? const Color(0xFF8B5CF6).withValues(alpha: 0.06)
              : Colors.transparent,
        ),
        child: Row(
          children: [
            if (hasEmployee) ...[
              CircleAvatar(
                radius: 14,
                backgroundColor: const Color(0xFF8B5CF6),
                child: Text(
                  _assignedEmployeeName.isNotEmpty
                      ? _assignedEmployeeName[0].toUpperCase()
                      : '?',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _assignedEmployeeName,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
              ),
              Icon(
                LucideIcons.chevronsUpDown,
                size: 14,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            ] else ...[
              Icon(
                LucideIcons.userSearch,
                size: 16,
                color: isDark ? Colors.white38 : Colors.black45,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Select Employee…',
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white38 : Colors.black45,
                  ),
                ),
              ),
              Icon(
                LucideIcons.chevronsUpDown,
                size: 14,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPriorityDropdown() {
    return DropdownButtonFormField<String>(
      initialValue: _priority,
      decoration: _inputDecoration(
        null,
      ).copyWith(prefixIcon: Icon(LucideIcons.flag, size: 16)),
      isExpanded: true,
      items: TodayTask.priorities.map((p) {
        final color = TodayTask.priorityColorFor(p);
        return DropdownMenuItem(
          value: p,
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(p, style: const TextStyle(fontSize: 13)),
            ],
          ),
        );
      }).toList(),
      onChanged: (v) => setState(() => _priority = v!),
    );
  }

  Widget _buildStatusDropdown() {
    return DropdownButtonFormField<String>(
      initialValue: _status,
      decoration: _inputDecoration(
        null,
      ).copyWith(prefixIcon: Icon(LucideIcons.activity, size: 16)),
      isExpanded: true,
      items: TodayTask.statuses.map((s) {
        final color = TodayTask.statusColorFor(s);
        return DropdownMenuItem(
          value: s,
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(s, style: const TextStyle(fontSize: 13)),
            ],
          ),
        );
      }).toList(),
      onChanged: (v) => setState(() => _status = v!),
    );
  }

  Widget _buildDropdown<T>({
    required T value,
    required List<T> items,
    required ValueChanged<T?> onChanged,
    required IconData icon,
  }) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      decoration: _inputDecoration(
        null,
      ).copyWith(prefixIcon: Icon(icon, size: 16)),
      isExpanded: true,
      items: items
          .map(
            (i) => DropdownMenuItem(
              value: i,
              child: Text('$i', style: const TextStyle(fontSize: 13)),
            ),
          )
          .toList(),
      onChanged: onChanged,
    );
  }

  Widget _buildDateButton() {
    return OutlinedButton.icon(
      icon: const Icon(LucideIcons.calendar, size: 15),
      label: Text(
        _dueDate == null
            ? 'Set Date'
            : '${_dueDate!.day.toString().padLeft(2, '0')}/${_dueDate!.month.toString().padLeft(2, '0')}/${_dueDate!.year}',
        style: const TextStyle(fontSize: 12),
        overflow: TextOverflow.ellipsis,
      ),
      onPressed: _pickDate,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        alignment: Alignment.centerLeft,
      ),
    );
  }

  Widget _buildTimeButton() {
    return OutlinedButton.icon(
      icon: const Icon(LucideIcons.clock, size: 15),
      label: Text(
        _dueTime == null ? 'Set Time' : _dueTime!.format(context),
        style: const TextStyle(fontSize: 12),
        overflow: TextOverflow.ellipsis,
      ),
      onPressed: _pickTime,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        alignment: Alignment.centerLeft,
      ),
    );
  }

  Widget _sectionLabel(String label) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: Theme.of(context).brightness == Brightness.dark
            ? Colors.white54
            : Colors.black54,
        letterSpacing: 0.3,
      ),
    ),
  );

  InputDecoration _inputDecoration(String? hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(fontSize: 13),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    isDense: true,
  );
}

// ═══════════════════════════════════════════════════════════════════════════════
//  Employee Picker Dialog (searchable, shows Avatar + Name + ID + Department)
// ═══════════════════════════════════════════════════════════════════════════════

class _EmployeePickerDialog extends StatefulWidget {
  final List<EmployeeModel> employees;
  const _EmployeePickerDialog({required this.employees});

  @override
  State<_EmployeePickerDialog> createState() => _EmployeePickerDialogState();
}

class _EmployeePickerDialogState extends State<_EmployeePickerDialog> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<EmployeeModel> get _filtered {
    if (_query.isEmpty) return widget.employees;
    return widget.employees.where((e) {
      final q = _query.toLowerCase();
      return e.name.toLowerCase().contains(q) ||
          e.id.toLowerCase().contains(q) ||
          e.department.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final filtered = _filtered;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SizedBox(
        width: 400,
        height: 480,
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 16, 12),
              child: Row(
                children: [
                  const Icon(Icons.people_alt_outlined, size: 20),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Select Employee',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Search
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _searchCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Search by name, ID or department…',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  isDense: true,
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 16),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                ),
                onChanged: (v) =>
                    setState(() => _query = v.toLowerCase().trim()),
              ),
            ),

            // List
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.person_off_outlined,
                            size: 36,
                            color: isDark ? Colors.white24 : Colors.black26,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No employees found',
                            style: TextStyle(
                              color: isDark ? Colors.white54 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final emp = filtered[i];
                        return _EmployeeTile(
                          employee: emp,
                          isDark: isDark,
                          onTap: () => Navigator.pop(context, emp),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Employee List Tile ─────────────────────────────────────────────────────────

class _EmployeeTile extends StatefulWidget {
  final EmployeeModel employee;
  final bool isDark;
  final VoidCallback onTap;

  const _EmployeeTile({
    required this.employee,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_EmployeeTile> createState() => _EmployeeTileState();
}

class _EmployeeTileState extends State<_EmployeeTile> {
  bool _hovered = false;

  String get _initials {
    final parts = widget.employee.name.trim().split(' ');
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    return parts[0].isNotEmpty ? parts[0][0].toUpperCase() : '?';
  }

  Color get _avatarColor {
    // Deterministic colour from name hash
    final colors = [
      const Color(0xFF6366F1),
      const Color(0xFF8B5CF6),
      const Color(0xFF10B981),
      const Color(0xFFF59E0B),
      const Color(0xFFEF4444),
      const Color(0xFF3B82F6),
    ];
    return colors[widget.employee.name.hashCode.abs() % colors.length];
  }

  @override
  Widget build(BuildContext context) {
    final emp = widget.employee;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: _hovered
                ? (widget.isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : const Color(0xFFF8FAFC))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              // Avatar
              CircleAvatar(
                radius: 18,
                backgroundColor: _avatarColor,
                child: Text(
                  _initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      emp.name,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: widget.isDark
                            ? Colors.white
                            : const Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${emp.id} · ${emp.department}',
                      style: TextStyle(
                        fontSize: 11,
                        color: widget.isDark ? Colors.white54 : Colors.black45,
                      ),
                    ),
                  ],
                ),
              ),
              // Status dot
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: emp.status == 'Active'
                      ? const Color(0xFF10B981)
                      : Colors.grey,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
