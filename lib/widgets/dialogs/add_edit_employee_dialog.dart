import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../providers/employees_provider.dart';
import '../../theme/app_colors.dart';
import '../../utils/workspace_utils.dart';
import '../common/custom_overlay_dropdown.dart';

const List<String> _employeeDepartments = [
  'Engineering',
  'Design',
  'Sales',
  'HR',
  'Marketing',
  'Finance',
];

const List<String> _employeeStatuses = [
  'Active',
  'On Leave',
  'Inactive',
];

/// Opens the canonical Add / Edit Employee dialog.
/// Preserves the real PostgreSQL backend provisioning flow via [employeeServiceProvider]
/// and refreshes [employeesProvider].
Future<void> showAddEditEmployeeDialog(
  BuildContext context, {
  EmployeeModel? existing,
}) async {
  return showWorkspaceDialog<void>(
    context: context,
    builder: (ctx) => _AddEditEmployeeDialogContent(existing: existing),
  );
}

class _AddEditEmployeeDialogContent extends ConsumerStatefulWidget {
  final EmployeeModel? existing;

  const _AddEditEmployeeDialogContent({this.existing});

  @override
  ConsumerState<_AddEditEmployeeDialogContent> createState() =>
      _AddEditEmployeeDialogContentState();
}

class _AddEditEmployeeDialogContentState
    extends ConsumerState<_AddEditEmployeeDialogContent> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameC;
  late final TextEditingController _emailC;
  late final TextEditingController _phoneC;
  late final TextEditingController _empIdC;
  late final TextEditingController _designationC;
  late final TextEditingController _passwordC;
  late final TextEditingController _salaryC;
  late final TextEditingController _targetHoursC;

  late String _dept;
  late String _status;
  String? _avatarId;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameC = TextEditingController(text: e?.name ?? '');
    _emailC = TextEditingController(text: e?.email ?? '');
    _phoneC = TextEditingController(text: e?.phone ?? '');
    _empIdC = TextEditingController(text: e?.employeeId ?? '');
    _designationC = TextEditingController(
      text: (e?.designation != null && e!.designation.isNotEmpty)
          ? e.designation
          : (e?.role ?? ''),
    );
    _passwordC = TextEditingController();
    _salaryC = TextEditingController(
      text: e != null && e.salary > 0 ? e.salary.toStringAsFixed(0) : '',
    );
    _targetHoursC = TextEditingController(
      text: (e != null && e.targetHours > 0)
          ? (e.targetHours % 1 == 0
              ? e.targetHours.toInt().toString()
              : e.targetHours.toString())
          : '8',
    );
    _dept = (e != null && _employeeDepartments.contains(e.department))
        ? e.department
        : 'Engineering';
    _status = (e != null && _employeeStatuses.contains(e.status))
        ? e.status
        : 'Active';
    _avatarId = e?.avatarId;
  }

  @override
  void dispose() {
    _nameC.dispose();
    _emailC.dispose();
    _phoneC.dispose();
    _empIdC.dispose();
    _designationC.dispose();
    _passwordC.dispose();
    _salaryC.dispose();
    _targetHoursC.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    try {
      if (widget.existing == null) {
        // Canonical Backend User Provisioning
        final auth = ref.read(employeeServiceProvider);
        final targetH = double.tryParse(_targetHoursC.text.trim()) ?? 8.0;
        await auth.createEmployee({
          'name': _nameC.text.trim(),
          'email': _emailC.text.trim(),
          'employee_id': _empIdC.text.trim(),
          'department': _dept,
          'designation': _designationC.text.trim(),
          'password': _passwordC.text,
          'phone': _phoneC.text.trim(),
          'salary': double.tryParse(_salaryC.text.replaceAll(',', '')) ?? 0.0,
          'status': _status,
          'avatar_id': _avatarId,
          'target_hours': targetH,
        });
        await ref.read(employeesProvider.notifier).refresh();
      } else {
        final existing = widget.existing!;
        final targetH = double.tryParse(_targetHoursC.text.trim()) ?? 8.0;
        final updated = EmployeeModel(
          id: existing.id,
          employeeId: existing.employeeId,
          name: _nameC.text.trim(),
          email: _emailC.text.trim(),
          phone: _phoneC.text.trim(),
          role: existing.role,
          designation: _designationC.text.trim(),
          department: _dept,
          status: _status,
          passwordStatus: existing.passwordStatus,
          joinDate: existing.joinDate,
          salary: double.tryParse(_salaryC.text.replaceAll(',', '')) ?? 0.0,
          avatarId: _avatarId,
          targetHours: targetH,
        );
        await ref.read(employeesProvider.notifier).updateEmployee(updated);
      }

      if (mounted) {
        navigator.pop();
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              widget.existing == null
                  ? 'Employee created successfully.'
                  : 'Employee updated successfully.',
            ),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEdit = widget.existing != null;

    final surfaceBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final labelColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

    return Dialog(
      backgroundColor: surfaceBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 580,
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header ─────────────────────────────────────────
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        isEdit ? LucideIcons.userCheck : LucideIcons.userPlus,
                        color: AppColors.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isEdit ? 'Edit Employee' : 'Add New Employee',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isEdit
                                ? 'Update employee profile & role configuration'
                                : 'Provision employee profile and authentication account',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? Colors.white60
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 18),
                      tooltip: 'Close',
                      onPressed:
                          _isSaving ? null : () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // ── Row 1: Full Name & Email ───────────────────────
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildFormField(
                        label: 'Full Name *',
                        controller: _nameC,
                        icon: LucideIcons.user,
                        isDark: isDark,
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildFormField(
                        label: 'Email Address *',
                        controller: _emailC,
                        icon: LucideIcons.mail,
                        isDark: isDark,
                        keyboardType: TextInputType.emailAddress,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Required';
                          if (!v.contains('@') || !v.contains('.')) {
                            return 'Invalid email';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Row 2: Employee ID & Initial Password / Phone ──
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildFormField(
                        label: 'Employee ID *',
                        controller: _empIdC,
                        icon: LucideIcons.idCard,
                        isDark: isDark,
                        enabled: !isEdit,
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                    ),
                    const SizedBox(width: 14),
                    if (!isEdit)
                      Expanded(
                        child: _buildFormField(
                          label: 'Initial Password *',
                          controller: _passwordC,
                          icon: LucideIcons.lock,
                          isDark: isDark,
                          obscureText: true,
                          validator: (v) {
                            if (v == null || v.isEmpty) return 'Required';
                            if (v.length < 6) return 'Min 6 characters';
                            return null;
                          },
                        ),
                      )
                    else
                      Expanded(
                        child: _buildFormField(
                          label: 'Phone Number',
                          controller: _phoneC,
                          icon: LucideIcons.phone,
                          isDark: isDark,
                          keyboardType: TextInputType.phone,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Row 3: Phone (if new) / Status (if edit) & Designation ──
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!isEdit)
                      Expanded(
                        child: _buildFormField(
                          label: 'Phone Number',
                          controller: _phoneC,
                          icon: LucideIcons.phone,
                          isDark: isDark,
                          keyboardType: TextInputType.phone,
                        ),
                      )
                    else
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Account Status',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: labelColor,
                              ),
                            ),
                            const SizedBox(height: 6),
                            CustomOverlayDropdown<String>(
                              label: '',
                              hint: 'Select Status',
                              value: _status,
                              items: _employeeStatuses,
                              itemLabel: (s) => s,
                              prefixIcon: LucideIcons.checkCircle,
                              isDark: isDark,
                              height: 44,
                              borderRadius: BorderRadius.circular(10),
                              onChanged: (v) {
                                setState(() => _status = v);
                              },
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildFormField(
                        label: 'Designation / Role *',
                        controller: _designationC,
                        icon: LucideIcons.briefcase,
                        isDark: isDark,
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Row 4: Department & Monthly Salary ─────────────
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Department *',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: labelColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          CustomOverlayDropdown<String>(
                            label: '',
                            hint: 'Select Department',
                            value: _dept,
                            items: _employeeDepartments,
                            itemLabel: (d) => d,
                            prefixIcon: LucideIcons.building2,
                            isDark: isDark,
                            height: 44,
                            borderRadius: BorderRadius.circular(10),
                            onChanged: (v) {
                              setState(() => _dept = v);
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildFormField(
                        label: 'Monthly Salary (₹) *',
                        controller: _salaryC,
                        icon: LucideIcons.indianRupee,
                        prefixText: '₹ ',
                        isDark: isDark,
                        keyboardType: TextInputType.number,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Required';
                          final num = double.tryParse(v.replaceAll(',', ''));
                          if (num == null || num < 0) return 'Invalid salary';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Row 5: Daily Shift / Working Hours ───────────────
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Daily Shift Target (Hours) *',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: labelColor,
                          ),
                        ),
                        // Quick Presets
                        Row(
                          children: [
                            _buildShiftPresetChip('Full-Time (8h)', '8', isDark),
                            const SizedBox(width: 6),
                            _buildShiftPresetChip('Part-Time (4h)', '4', isDark),
                            const SizedBox(width: 6),
                            _buildShiftPresetChip('Intern (6h)', '6', isDark),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _buildFormField(
                      label: '',
                      controller: _targetHoursC,
                      icon: LucideIcons.clock,
                      isDark: isDark,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Required';
                        final h = double.tryParse(v.trim());
                        if (h == null || h <= 0 || h > 24) return 'Enter 1 to 24 hours';
                        return null;
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // ── Action Buttons ─────────────────────────────────
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed:
                          _isSaving ? null : () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        side: BorderSide(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.15)
                              : const Color(0xFFCBD5E1),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: _isSaving ? null : _handleSave,
                      style: FilledButton.styleFrom(
                        backgroundColor: isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF1F5F9),
                        foregroundColor:
                            isDark ? AppColors.primaryLight : AppColors.primary,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        side: BorderSide(
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFE2E8F0),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      icon: _isSaving
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: isDark
                                    ? AppColors.primaryLight
                                    : AppColors.primary,
                              ),
                            )
                          : Icon(
                              isEdit ? LucideIcons.check : LucideIcons.userPlus,
                              size: 16,
                              color: isDark
                                  ? AppColors.primaryLight
                                  : AppColors.primary,
                            ),
                      label: Text(
                        _isSaving
                            ? 'Saving...'
                            : (isEdit ? 'Save Changes' : 'Add Employee'),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? AppColors.primaryLight
                              : AppColors.primary,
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

  Widget _buildFormField({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    required bool isDark,
    bool enabled = true,
    bool obscureText = false,
    TextInputType? keyboardType,
    String? prefixText,
    String? Function(String?)? validator,
  }) {
    final labelColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: labelColor,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          enabled: enabled,
          obscureText: obscureText,
          keyboardType: keyboardType,
          validator: validator,
          style: TextStyle(
            fontSize: 13.5,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: isDark
                ? (enabled
                    ? const Color(0xFF0F172A)
                    : Colors.white.withValues(alpha: 0.02))
                : (enabled ? const Color(0xFFF8FAFC) : const Color(0xFFF1F5F9)),
            prefixText: prefixText,
            prefixStyle: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : const Color(0xFF334155),
            ),
            prefixIcon: Icon(
              icon,
              size: 16,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.10)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.10)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(
                color: AppColors.primary,
                width: 1.5,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildShiftPresetChip(String label, String hours, bool isDark) {
    final isSelected = _targetHoursC.text.trim() == hours;
    return InkWell(
      onTap: () {
        setState(() {
          _targetHoursC.text = hours;
        });
      },
      borderRadius: BorderRadius.circular(6),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: 0.15)
              : (isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected
                ? AppColors.primary
                : (isDark ? Colors.white.withValues(alpha: 0.10) : const Color(0xFFE2E8F0)),
            width: isSelected ? 1.2 : 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected
                ? AppColors.primary
                : (isDark ? Colors.white70 : const Color(0xFF475569)),
          ),
        ),
      ),
    );
  }
}
