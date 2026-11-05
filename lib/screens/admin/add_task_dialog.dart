import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';

import '../../theme/app_colors.dart';
import '../../widgets/common/custom_overlay_dropdown.dart';
import '../../providers/project_task_provider.dart';
import 'admin_employees_screen.dart' show employeesProvider;

class AddTaskDialog extends ConsumerStatefulWidget {
  final String projectId;

  const AddTaskDialog({super.key, required this.projectId});

  @override
  ConsumerState<AddTaskDialog> createState() => _AddTaskDialogState();
}

class _AddTaskDialogState extends ConsumerState<AddTaskDialog> {
  late final TextEditingController _codeCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;

  String? _selectedEmployee;
  String _selectedPriority = 'Medium';
  DateTime _selectedDueDate = DateTime.now().add(const Duration(days: 14));
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _codeCtrl = TextEditingController(text: 'TASK-1');
    _titleCtrl = TextEditingController();
    _descCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final employees = ref.watch(employeesProvider);
    final employeeNames = employees.map((e) => e.name).where((n) => n.isNotEmpty).toSet().toList();
    if (employeeNames.isEmpty) employeeNames.add('Unassigned');
    final activeEmployee =
        (_selectedEmployee != null && employeeNames.contains(_selectedEmployee))
        ? _selectedEmployee!
        : employeeNames.first;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Container(
        width: 520,
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        padding: const EdgeInsets.all(28),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      alignment: Alignment.center,
                      child: const Icon(
                        LucideIcons.listPlus,
                        color: AppColors.primary,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Add New Task',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Create and assign a task for this project.',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondaryLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 20),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 130,
                      child: TextFormField(
                        controller: _codeCtrl,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                        decoration: InputDecoration(
                          labelText: 'Task #',
                          hintText: 'TASK-1',
                          prefixIcon: const Icon(LucideIcons.hash, size: 16),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _titleCtrl,
                        decoration: InputDecoration(
                          labelText: 'Task Title *',
                          hintText: 'e.g. Design Landing Page Wireframes',
                          prefixIcon: const Icon(LucideIcons.type, size: 18),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Title is required'
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _descCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: 'Description',
                    hintText:
                        'Add task details, requirements, or instructions...',
                    prefixIcon: const Padding(
                      padding: EdgeInsets.only(bottom: 40),
                      child: Icon(LucideIcons.fileText, size: 18),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: CustomOverlayDropdown<String>(
                        label: 'Assign To',
                        value: activeEmployee,
                        items: employeeNames,
                        itemLabel: (e) => e,
                        prefixIcon: LucideIcons.userPlus,
                        isDark: Theme.of(context).brightness == Brightness.dark,
                        onChanged: (v) {
                          setState(() => _selectedEmployee = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: CustomOverlayDropdown<String>(
                        label: 'Priority',
                        value: _selectedPriority,
                        items: const ['Low', 'Medium', 'High'],
                        itemLabel: (p) => p,
                        prefixIcon: LucideIcons.flag,
                        isDark: Theme.of(context).brightness == Brightness.dark,
                        onChanged: (v) {
                          setState(() => _selectedPriority = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Date Picker
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _selectedDueDate,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) {
                      setState(() => _selectedDueDate = picked);
                    }
                  },
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Due Date',
                      prefixIcon: const Icon(LucideIcons.calendar, size: 18),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                    ),
                    child: Text(
                      DateFormat('d MMM yyyy').format(_selectedDueDate),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Buttons
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          foregroundColor: isDark ? Colors.white70 : const Color(0xFF475569),
                          side: BorderSide(
                            color: isDark ? Colors.white70 : const Color(0xFF475569),
                            width: 1.0,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _submitTask,
                        icon: Icon(
                          LucideIcons.listPlus,
                          size: 18,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                        label: Text(
                          'Create Task',
                          style: TextStyle(
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          side: BorderSide(
                            color: isDark ? Colors.white70 : const Color(0xFF475569),
                            width: 1.0,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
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
    );
  }

  void _submitTask() {
    if (_formKey.currentState?.validate() ?? false) {
      final employees = ref.read(employeesProvider);
      final employeeNames = employees.map((e) => e.name).toList();
      final defaultEmp = employeeNames.isNotEmpty
          ? employeeNames.first
          : 'Unassigned';
      final assignedTo =
          (_selectedEmployee != null &&
              employeeNames.contains(_selectedEmployee))
          ? _selectedEmployee!
          : defaultEmp;

      final code = _codeCtrl.text.trim();
      final rawTitle = _titleCtrl.text.trim();
      final fullTitle = code.isNotEmpty ? '[$code] $rawTitle' : rawTitle;

      ref
          .read(projectTasksProvider.notifier)
          .addTask(
            projectId: widget.projectId,
            title: fullTitle,
            description: _descCtrl.text.trim(),
            assignedTo: assignedTo,
            priority: _selectedPriority,
            dueDate: _selectedDueDate,
          );
      Navigator.of(context).pop();
    }
  }
}
