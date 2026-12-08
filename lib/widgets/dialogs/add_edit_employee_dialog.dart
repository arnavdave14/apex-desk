import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../providers/employees_provider.dart';
import '../../theme/app_colors.dart';
import '../../utils/form_validators.dart';
import '../../utils/workspace_utils.dart';
import '../common/custom_overlay_dropdown.dart';
import '../premium/toast_service.dart';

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

const List<String> _standardDesignations = [
  'Department Head',
  'Team Lead',
  'Project Manager',
  'Senior Software Engineer',
  'Software Engineer',
  'Full Stack Developer',
  'Frontend Developer',
  'Backend Developer',
  'QA Automation Engineer',
  'UI/UX Designer',
  'Product Designer',
  'HR Executive',
  'Sales Executive',
  'Operations Specialist',
  'Staff / Associate',
];
const String _customDesignationOption = '+ Custom Role...';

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
  late DateTime _joiningDate;
  String? _avatarId;
  bool _isSaving = false;
  Timer? _checkDebounce;
  String? _nameDupError;
  String? _emailDupError;
  String? _empIdDupError;
  bool _obscurePassword = true;
  bool _showPasswordUpdate = false;
  bool _isCustomDesignation = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameC = TextEditingController(text: e?.name ?? '');
    _emailC = TextEditingController(text: e?.email ?? '');
    _phoneC = TextEditingController(
      text: e != null ? FormValidators.stripCountryCode91(e.phone) : '',
    );
    _empIdC = TextEditingController(text: e?.employeeId ?? '');
    final initialDesig = (e != null && e.designation.isNotEmpty)
        ? e.designation
        : ((e != null && e.role.isNotEmpty) ? e.role : 'Software Engineer');
    _isCustomDesignation = !_standardDesignations.contains(initialDesig);
    _designationC = TextEditingController(text: initialDesig);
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
    _joiningDate = e?.joinDate ?? DateTime.now();
    _avatarId = e?.avatarId;
  }

  @override
  void dispose() {
    _checkDebounce?.cancel();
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

  void _scheduleAvailabilityCheck() {
    _checkDebounce?.cancel();
    _checkDebounce = Timer(const Duration(milliseconds: 300), () {
      _runAvailabilityCheck();
    });
  }

  Future<bool> _runAvailabilityCheck() async {
    final isEdit = widget.existing != null;
    final name = _nameC.text.trim();
    final email = _emailC.text.trim();
    final empId = isEdit ? null : _empIdC.text.trim();

    if (name.isEmpty && email.isEmpty && (empId == null || empId.isEmpty)) {
      if (mounted) {
        setState(() {
          _nameDupError = null;
          _emailDupError = null;
          _empIdDupError = null;
        });
      }
      return true;
    }

    final result = await ref.read(employeeServiceProvider).checkAvailability(
      employeeId: empId,
      name: name,
      email: email,
      excludeId: widget.existing?.id,
    );

    if (!mounted) return true;
    setState(() {
      _nameDupError = result['name_exists'] == true
          ? (result['name_message']?.toString() ?? 'Employee name already exists.')
          : null;
      _emailDupError = result['email_exists'] == true
          ? (result['email_message']?.toString() ?? 'An employee with this email already exists.')
          : null;
      _empIdDupError = result['employee_id_exists'] == true
          ? (result['employee_id_message']?.toString() ??
              'Employee ID already exists or was previously used.')
          : null;
    });
    return result['available'] != false;
  }

  Future<void> _pickJoiningDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _joiningDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _joiningDate = picked);
    }
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    final navigator = Navigator.of(context);
    final available = await _runAvailabilityCheck();
    if (!available) {
      if (mounted) {
        setState(() => _isSaving = false);
        _formKey.currentState!.validate();
      }
      return;
    }
    final joinDateIso = DateFormat('yyyy-MM-dd').format(_joiningDate);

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
          'joining_date': joinDateIso,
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
          employeeId: _empIdC.text.trim().isNotEmpty
              ? _empIdC.text.trim()
              : existing.employeeId,
          name: _nameC.text.trim(),
          email: _emailC.text.trim(),
          phone: _phoneC.text.trim(),
          role: existing.role,
          designation: _designationC.text.trim(),
          department: _dept,
          status: _status,
          passwordStatus: (_showPasswordUpdate && _passwordC.text.trim().isNotEmpty)
              ? 'SET'
              : existing.passwordStatus,
          joinDate: _joiningDate,
          salary: double.tryParse(_salaryC.text.replaceAll(',', '')) ?? 0.0,
          avatarId: _avatarId,
          targetHours: targetH,
        );
        await ref.read(employeesProvider.notifier).updateEmployee(
              updated,
              password: (_showPasswordUpdate && _passwordC.text.trim().isNotEmpty)
                  ? _passwordC.text.trim()
                  : null,
            );
      }

      if (mounted) {
        navigator.pop();
        ToastService.success(
          context,
          widget.existing == null
              ? 'Employee added (DOJ: ${DateFormat('dd MMM yyyy').format(_joiningDate)}).'
              : 'Employee details updated.',
          title: widget.existing == null ? 'Employee Added' : 'Updated',
          source: 'Employees',
        );
      }
    } catch (e) {
      if (mounted) {
        ToastService.error(
          context,
          e.toString(),
          title: 'Save Failed',
          source: 'Employees',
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
                        hintText: 'e.g. Aarav Sharma',
                        inputFormatters: FormValidators.nameInputFormatters,
                        errorText: _nameDupError,
                        onChanged: (_) {
                          if (_nameDupError != null) {
                            setState(() => _nameDupError = null);
                          }
                          _scheduleAvailabilityCheck();
                        },
                        validator: (v) {
                          final regErr = FormValidators.validateName(v);
                          if (regErr != null) return regErr;
                          if (_nameDupError != null) return _nameDupError;
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildFormField(
                        label: 'Email Address *',
                        controller: _emailC,
                        icon: LucideIcons.mail,
                        isDark: isDark,
                        hintText: 'name@company.com',
                        keyboardType: TextInputType.emailAddress,
                        inputFormatters: FormValidators.emailInputFormatters,
                        errorText: _emailDupError,
                        onChanged: (_) {
                          if (_emailDupError != null) {
                            setState(() => _emailDupError = null);
                          }
                          _scheduleAvailabilityCheck();
                        },
                        validator: (v) {
                          final regErr = FormValidators.validateEmail(v);
                          if (regErr != null) return regErr;
                          if (_emailDupError != null) return _emailDupError;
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
                        hintText: 'e.g. EMP001',
                        inputFormatters:
                            FormValidators.employeeIdInputFormatters,
                        errorText: _empIdDupError,
                        onChanged: (_) {
                          if (_empIdDupError != null) {
                            setState(() => _empIdDupError = null);
                          }
                          _scheduleAvailabilityCheck();
                        },
                        validator: (v) {
                          final regErr = FormValidators.validateEmployeeId(v);
                          if (regErr != null) return regErr;
                          if (_empIdDupError != null) return _empIdDupError;
                          return null;
                        },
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
                          obscureText: _obscurePassword,
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? LucideIcons.eyeOff
                                  : LucideIcons.eye,
                              size: 16,
                              color: isDark
                                  ? Colors.white54
                                  : const Color(0xFF64748B),
                            ),
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                          ),
                          hintText: 'Min 6 chars (no spaces)',
                          inputFormatters: [
                            FilteringTextInputFormatter.deny(RegExp(r'\s')),
                          ],
                          validator: (v) {
                            if (v == null || v.isEmpty) return 'Required';
                            if (!RegExp(r'^\S{6,64}$').hasMatch(v)) {
                              return 'Min 6 characters, no spaces';
                            }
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
                          hintText: '10 digits (without +91)',
                          helperText: 'Numbers only, do not write +91',
                          keyboardType: TextInputType.number,
                          inputFormatters:
                              FormValidators.mobile10InputFormatters,
                          validator: (v) =>
                              FormValidators.validateMobile10Digits(v),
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
                          hintText: '10 digits (without +91)',
                          helperText: 'Numbers only, do not write +91',
                          keyboardType: TextInputType.number,
                          inputFormatters:
                              FormValidators.mobile10InputFormatters,
                          validator: (v) =>
                              FormValidators.validateMobile10Digits(v),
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Designation / Role *',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: labelColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          CustomOverlayDropdown<String>(
                            label: '',
                            hint: 'Select Designation',
                            value: _isCustomDesignation
                                ? _customDesignationOption
                                : (_standardDesignations.contains(_designationC.text)
                                    ? _designationC.text
                                    : _standardDesignations.first),
                            items: const [
                              ..._standardDesignations,
                              _customDesignationOption,
                            ],
                            itemLabel: (d) => d,
                            prefixIcon: LucideIcons.briefcase,
                            isDark: isDark,
                            height: 44,
                            borderRadius: BorderRadius.circular(10),
                            onChanged: (v) {
                              setState(() {
                                if (v == _customDesignationOption) {
                                  _isCustomDesignation = true;
                                  if (_standardDesignations
                                      .contains(_designationC.text)) {
                                    _designationC.clear();
                                  }
                                } else {
                                  _isCustomDesignation = false;
                                  _designationC.text = v;
                                }
                              });
                            },
                          ),
                          if (_isCustomDesignation) ...[
                            const SizedBox(height: 8),
                            _buildFormField(
                              label: 'Custom Role Name *',
                              controller: _designationC,
                              icon: LucideIcons.briefcase,
                              isDark: isDark,
                              hintText: 'e.g. DevOps Engineer',
                              validator: FormValidators.validateDesignation,
                            ),
                          ],
                        ],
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
                        isDark: isDark,
                        hintText: 'e.g. 25000',
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters:
                            FormValidators.decimalNumberInputFormatters,
                        validator: FormValidators.validateSalary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Row 5: Date of Joining (DOJ) ───────────────────
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Date of Joining (DOJ) *',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: labelColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: _pickJoiningDate,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0F172A)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.calendarDays,
                              size: 16,
                              color: isDark
                                  ? AppColors.primaryLight
                                  : AppColors.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                DateFormat('dd MMM yyyy (EEE)')
                                    .format(_joiningDate),
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                            ),
                            Text(
                              'Change',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? AppColors.primaryLight
                                    : AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Row 6: Daily Shift / Working Hours ───────────────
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
                      hintText: 'e.g. 8',
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters:
                          FormValidators.decimalNumberInputFormatters,
                      validator: FormValidators.validateShiftHours,
                    ),
                  ],
                ),
                if (isEdit) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F172A).withValues(alpha: 0.6)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _showPasswordUpdate
                            ? AppColors.primary.withValues(alpha: 0.4)
                            : (isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : const Color(0xFFE2E8F0)),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(
                                LucideIcons.keyRound,
                                size: 15,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Account Password',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF0F172A),
                                    ),
                                  ),
                                  Text(
                                    widget.existing?.passwordStatus == 'SET'
                                        ? 'Password is configured (••••••••)'
                                        : 'Password not set / temporary',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark
                                          ? Colors.white54
                                          : const Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () {
                                setState(() {
                                  _showPasswordUpdate = !_showPasswordUpdate;
                                  if (!_showPasswordUpdate) _passwordC.clear();
                                });
                              },
                              icon: Icon(
                                _showPasswordUpdate
                                    ? LucideIcons.x
                                    : LucideIcons.lock,
                                size: 13,
                                color: _showPasswordUpdate
                                    ? AppColors.error
                                    : AppColors.primary,
                              ),
                              label: Text(
                                _showPasswordUpdate ? 'Cancel' : 'Update Password',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: _showPasswordUpdate
                                      ? AppColors.error
                                      : AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_showPasswordUpdate) ...[
                          const SizedBox(height: 10),
                          _buildFormField(
                            label: 'New Password',
                            controller: _passwordC,
                            icon: LucideIcons.lock,
                            isDark: isDark,
                            obscureText: _obscurePassword,
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? LucideIcons.eyeOff
                                    : LucideIcons.eye,
                                size: 16,
                                color: isDark
                                    ? Colors.white54
                                    : const Color(0xFF64748B),
                              ),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                            ),
                            hintText: 'Min 6 chars (no spaces)',
                            helperText:
                                'Enter new password to reset employee login',
                            inputFormatters: [
                              FilteringTextInputFormatter.deny(RegExp(r'\s')),
                            ],
                            validator: (v) {
                              if (!_showPasswordUpdate) return null;
                              if (v == null || v.isEmpty) {
                                return 'Enter a password or click Cancel';
                              }
                              if (!RegExp(r'^\S{6,64}$').hasMatch(v)) {
                                return 'Min 6 characters, no spaces';
                              }
                              return null;
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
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
    Widget? suffixIcon,
    TextInputType? keyboardType,
    String? hintText,
    String? helperText,
    List<TextInputFormatter>? inputFormatters,
    String? errorText,
    ValueChanged<String>? onChanged,
    String? Function(String?)? validator,
  }) {
    final labelColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label.isNotEmpty) ...[
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: labelColor,
            ),
          ),
          const SizedBox(height: 6),
        ],
        TextFormField(
          controller: controller,
          enabled: enabled,
          obscureText: obscureText,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          onChanged: onChanged,
          validator: validator,
          style: TextStyle(
            fontSize: 13.5,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
          decoration: InputDecoration(
            isDense: true,
            hintText: hintText,
            hintStyle: TextStyle(
              fontSize: 12.5,
              color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
            ),
            helperText: helperText,
            helperStyle: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
            errorText: errorText,
            errorMaxLines: 2,
            filled: true,
            fillColor: isDark
                ? (enabled
                    ? const Color(0xFF0F172A)
                    : Colors.white.withValues(alpha: 0.02))
                : (enabled ? const Color(0xFFF8FAFC) : const Color(0xFFF1F5F9)),
            prefixIcon: Icon(
              icon,
              size: 16,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
            suffixIcon: suffixIcon,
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
