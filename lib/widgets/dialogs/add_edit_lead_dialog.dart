import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/inquiry_model.dart';
import '../../providers/activity_log_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/employees_provider.dart';
import '../../providers/inquiry_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/projects_provider.dart';
import '../../theme/app_colors.dart';
import '../../utils/formatters.dart';
import '../../utils/workspace_utils.dart';
import '../common/app_compact_dropdown.dart';

/// Opens the canonical Add / Edit Lead dialog.
/// Preserves the full CRM workflow, multi-contact management,
/// employee assignment, and backend persistence via [leadsProvider].
Future<void> showAddEditLeadDialog(
  BuildContext context, {
  InquiryModel? existing,
}) async {
  return showWorkspaceDialog<void>(
    context: context,
    builder: (ctx) => _AddEditLeadDialogContent(existing: existing),
  );
}

class _AddEditLeadDialogContent extends ConsumerStatefulWidget {
  final InquiryModel? existing;

  const _AddEditLeadDialogContent({this.existing});

  @override
  ConsumerState<_AddEditLeadDialogContent> createState() =>
      _AddEditLeadDialogContentState();
}

class _AddEditLeadDialogContentState
    extends ConsumerState<_AddEditLeadDialogContent> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameC;
  late final TextEditingController _companyNameC;
  late final TextEditingController _projectNameC;
  late final TextEditingController _emailC;
  late final TextEditingController _budgetC;
  late final TextEditingController _detailsC;
  late final TextEditingController _assignmentNoteC;
  late final TextEditingController _customLostReasonC;
  final TextEditingController _todoController = TextEditingController();

  final List<TextEditingController> _phoneControllers = [];
  int _primaryPhoneIndex = 0;

  late String _status;
  late String _priority;
  late String _temperature;
  String? _source;
  String? _requirementType;
  String? _preferredContactMethod;
  String? _lostReason;
  DateTime? _expectedCompletionDate;
  final List<String> _expectedDateTodos = [];

  String _assignmentMode = 'myself';
  String? _assignedEmployeeId;
  String? _assignedEmployeeName;

  bool _showMoreDetails = false;
  bool _isSaving = false;

  // Inline validation errors
  String? _nameError;
  String? _projectError;
  String? _phoneError;
  String? _emailError;
  String? _contactRequirementError;

  static const _sources = [
    'Website',
    'WhatsApp',
    'Instagram',
    'Facebook',
    'Referral',
    'Phone Call',
    'Walk-in',
    'Other',
  ];

  static const _requirementTypes = [
    'New Project',
    'Existing Project',
    'Maintenance / Support',
    'Upgrade / Modification',
    'Consultation',
    'Other',
  ];

  static const _preferredContactMethods = ['WhatsApp', 'Phone', 'Email'];

  @override
  void initState() {
    super.initState();
    final l = widget.existing;

    _nameC = TextEditingController(text: l?.clientName ?? '');
    _companyNameC = TextEditingController(text: l?.companyName ?? '');
    _projectNameC = TextEditingController(text: l?.projectName ?? '');
    _emailC = TextEditingController(text: l?.clientEmail ?? '');
    _budgetC = TextEditingController(
      text: l != null && l.budget > 0 ? l.budget.toStringAsFixed(0) : '',
    );
    _detailsC = TextEditingController(
      text: l != null && l.details.isNotEmpty
          ? l.details
          : (l?.requirements ?? ''),
    );
    _assignmentNoteC = TextEditingController(text: l?.assignmentNote ?? '');
    _customLostReasonC = TextEditingController();

    if (l != null && l.clientPhone.isNotEmpty) {
      _phoneControllers.add(TextEditingController(text: l.clientPhone));
    } else {
      _phoneControllers.add(TextEditingController());
    }

    _status = l?.status ?? 'New';
    _priority =
        (l?.priority != null && l!.priority.isNotEmpty) ? l.priority : 'Medium';
    _temperature = (l?.temperature != null && l!.temperature.isNotEmpty)
        ? l.temperature
        : 'Warm';
    _source = l?.source ?? 'Website';
    _requirementType = l?.requirementType;
    _preferredContactMethod = l?.preferredContactMethod ?? 'WhatsApp';
    _lostReason = l?.lostReason;
    _expectedCompletionDate = l?.expectedDecisionDate;

    if (l != null &&
        l.handlerType == 'EMPLOYEE' &&
        l.assignedEmployeeName != null) {
      _assignmentMode = 'employee';
      _assignedEmployeeId = l.assignedEmployeeId;
      _assignedEmployeeName = l.assignedEmployeeName;
    } else {
      _assignmentMode = 'myself';
    }
  }

  @override
  void dispose() {
    _nameC.dispose();
    _companyNameC.dispose();
    _projectNameC.dispose();
    _emailC.dispose();
    _budgetC.dispose();
    _detailsC.dispose();
    _assignmentNoteC.dispose();
    _customLostReasonC.dispose();
    _todoController.dispose();
    for (var c in _phoneControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _addPhoneField() {
    if (_phoneControllers.length >= 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Maximum 5 phone numbers allowed per lead.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() {
      _phoneControllers.add(TextEditingController());
    });
  }

  void _removePhoneField(int index) {
    if (_phoneControllers.length <= 1) return;
    setState(() {
      _phoneControllers[index].dispose();
      _phoneControllers.removeAt(index);
      if (_primaryPhoneIndex >= _phoneControllers.length) {
        _primaryPhoneIndex = 0;
      }
    });
  }

  bool _validateForm() {
    bool isValid = true;
    setState(() {
      // 1. Client Name Validation
      final name = _nameC.text.trim();
      if (name.isEmpty) {
        _nameError = 'Client Name is required.';
        isValid = false;
      } else if (RegExp(r'^\d+$').hasMatch(name)) {
        _nameError = 'Client Name cannot be a number.';
        isValid = false;
      } else if (!RegExp(r"^[A-Za-z][A-Za-z .'-]{1,49}$").hasMatch(name)) {
        _nameError =
            'Enter a valid name (letters, spaces, dots, hyphens only).';
        isValid = false;
      } else {
        _nameError = null;
      }

      // 2. Project Interest Validation
      final project = _projectNameC.text.trim();
      if (project.isEmpty) {
        _projectError = 'Project / Service Interest is required.';
        isValid = false;
      } else {
        _projectError = null;
      }

      // 3. Primary Phone Validation
      final primaryPhone = _phoneControllers.isNotEmpty
          ? _phoneControllers[_primaryPhoneIndex].text.trim()
          : '';
      if (primaryPhone.isNotEmpty) {
        final cleaned = primaryPhone
            .replaceAll(RegExp(r'[\s\-\(\)\+]'), '')
            .replaceFirst(RegExp(r'^91'), '');
        if (!RegExp(r'^[6-9]\d{9}$').hasMatch(cleaned)) {
          _phoneError = 'Enter a valid 10-digit Indian phone number.';
          isValid = false;
        } else {
          _phoneError = null;
        }
      } else {
        _phoneError = null;
      }

      // 4. Email Validation
      final email = _emailC.text.trim();
      if (email.isNotEmpty) {
        if (!RegExp(r'^[\w\.\-\+]+@[\w\-]+\.[a-zA-Z]{2,}$').hasMatch(email)) {
          _emailError = 'Enter a valid email address.';
          isValid = false;
        } else {
          _emailError = null;
        }
      } else {
        _emailError = null;
      }

      // 5. Contact Requirement (At least one contact method)
      if (primaryPhone.isEmpty && email.isEmpty) {
        _contactRequirementError =
            'Add at least one phone number or email address.';
        isValid = false;
      } else {
        _contactRequirementError = null;
      }
    });

    return isValid;
  }

  Future<void> _handleSave() async {
    if (!_validateForm()) return;

    final primaryPhoneRaw = _phoneControllers[_primaryPhoneIndex].text.trim();
    final primaryCleaned = primaryPhoneRaw
        .replaceAll(RegExp(r'[\s\-\(\)\+]'), '')
        .replaceFirst(RegExp(r'^91'), '');

    final extraPhones = _phoneControllers
        .map((c) => c.text
            .trim()
            .replaceAll(RegExp(r'[\s\-\(\)\+]'), '')
            .replaceFirst(RegExp(r'^91'), ''))
        .where((p) => p.isNotEmpty && p != primaryCleaned)
        .toSet()
        .toList();

    final rawBudget =
        _budgetC.text.trim().replaceAll(',', '').replaceAll('₹', '');
    final budgetVal = double.tryParse(rawBudget) ?? 0.0;

    final effectiveLostReason = _status == 'Lost'
        ? (_lostReason == 'Other'
            ? 'Other: ${_customLostReasonC.text.trim()}'
            : _lostReason)
        : null;

    final currentUser = ref.read(currentUserProvider).asData?.value;
    final currentUserName =
        (currentUser?.name != null && currentUser!.name.isNotEmpty)
            ? currentUser.name
            : 'Admin';
    final currentUserEmpId =
        (currentUser?.employeeId != null && currentUser!.employeeId!.isNotEmpty)
            ? currentUser.employeeId!
            : (currentUser?.email ?? 'admin');

    final isAssignToMyself = _assignmentMode == 'myself';

    String? finalNotes;
    if (_expectedCompletionDate != null && _expectedDateTodos.isNotEmpty) {
      final dateStr =
          DateFormat('dd MMM yyyy').format(_expectedCompletionDate!);
      final listStr = _expectedDateTodos.map((t) => '• $t').join('\n');
      finalNotes = '--- Tasks for $dateStr ---\n$listStr';
    }

    final lead = InquiryModel(
      id: widget.existing?.id ?? '',
      clientName: _nameC.text.trim(),
      companyName: _companyNameC.text.trim(),
      clientPhone: primaryCleaned,
      clientEmail: _emailC.text.trim(),
      projectName: _projectNameC.text.trim(),
      details: _detailsC.text.trim(),
      status: _status,
      priority: _priority,
      temperature: _temperature,
      source: _source,
      budget: budgetVal,
      handlerType: isAssignToMyself ? 'ADMIN' : 'EMPLOYEE',
      assignedEmployeeId:
          isAssignToMyself ? currentUserEmpId : _assignedEmployeeId,
      assignedEmployeeName:
          isAssignToMyself ? currentUserName : _assignedEmployeeName,
      assignedBy: currentUserName,
      assignmentNote: isAssignToMyself ? null : _assignmentNoteC.text.trim(),
      preferredContactMethod: _preferredContactMethod,
      requirementType: _requirementType,
      expectedDecisionDate: _expectedCompletionDate,
      notes: finalNotes,
      nextFollowup: widget.existing?.nextFollowup,
      lostReason: effectiveLostReason,
      createdBy: widget.existing?.createdBy ?? currentUserName,
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isSaving = true);

    try {
      if (widget.existing == null) {
        await ref
            .read(leadsProvider.notifier)
            .addLead(lead, extraPhones: extraPhones);

        // Activity log
        await ref.read(activityLogProvider.notifier).addLog(
              module: 'Lead',
              description: 'Added new lead: ${lead.clientName}',
              performedBy: currentUserName,
            );

        // Notification
        ref.read(notificationProvider.notifier).addNotification(
              AppNotification(
                title: 'New Lead Created',
                message: 'Lead for ${lead.clientName} added.',
                category: 'Leads',
                icon: LucideIcons.userPlus,
                time: 'Just now',
              ),
            );
      } else {
        await ref
            .read(leadsProvider.notifier)
            .updateLead(lead.id, lead.toUpdateJson());
      }

      if (mounted) {
        navigator.pop();
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              widget.existing == null
                  ? 'Lead created successfully!'
                  : 'Lead updated successfully!',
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
            content: Text('Failed to save lead: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEdit = widget.existing != null;
    final surfaceBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final labelColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

    final employees = ref.watch(employeesProvider);
    final projects = ref.watch(dynamicProjectsProvider);
    final currentUser = ref.watch(currentUserProvider).asData?.value;
    final currentUserName =
        (currentUser?.name != null && currentUser!.name.isNotEmpty)
            ? currentUser.name
            : 'Admin';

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
                // ── Header ──────────────────────────────────────────
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        isEdit ? LucideIcons.userCheck : LucideIcons.userPlus,
                        color: AppColors.warning,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isEdit ? 'Edit Lead' : 'Add New Lead',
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
                                ? 'Update lead qualification & assignment'
                                : 'Capture, qualify and assign project inquiry',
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

                // ── Row 1: Client Name & Company ────────────────────
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildFormField(
                        label: 'Client Name *',
                        controller: _nameC,
                        icon: LucideIcons.user,
                        hint: 'e.g. Rahul Sharma',
                        isDark: isDark,
                        errorText: _nameError,
                        onChanged: (_) {
                          if (_nameError != null) {
                            setState(() => _nameError = null);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildFormField(
                        label: 'Company / Business Name',
                        controller: _companyNameC,
                        icon: LucideIcons.building2,
                        hint: 'e.g. Tech24 Solutions',
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Row 2: Project Interest & Estimated Budget ──────
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildFormField(
                        label: 'Project / Service Interest *',
                        controller: _projectNameC,
                        icon: LucideIcons.briefcase,
                        hint: 'e.g. CRM Software, Mobile App',
                        isDark: isDark,
                        errorText: _projectError,
                        onChanged: (_) {
                          if (_projectError != null) {
                            setState(() => _projectError = null);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildFormField(
                        label: 'Estimated Budget (₹)',
                        controller: _budgetC,
                        icon: LucideIcons.indianRupee,
                        prefixText: '₹ ',
                        hint: 'e.g. 50,000',
                        isDark: isDark,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          IndianCurrencyFormatter(),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Section: Phone Numbers ──────────────────────────
                Text(
                  'Phone Number(s) *',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: labelColor,
                  ),
                ),
                const SizedBox(height: 6),
                ...List.generate(_phoneControllers.length, (index) {
                  final isPrimary = index == _primaryPhoneIndex;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _buildTextField(
                            controller: _phoneControllers[index],
                            icon: LucideIcons.phone,
                            hint: index == 0
                                ? 'Primary Phone (e.g. 9876543210)'
                                : 'Secondary Phone ${index + 1}',
                            isDark: isDark,
                            keyboardType: TextInputType.phone,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(10),
                            ],
                            errorText: index == 0 ? _phoneError : null,
                            onChanged: (_) {
                              if (_phoneError != null) {
                                setState(() => _phoneError = null);
                              }
                              if (_contactRequirementError != null) {
                                setState(() => _contactRequirementError = null);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: isPrimary
                              ? 'Primary Contact Number'
                              : 'Set as Primary',
                          child: InkWell(
                            onTap: () =>
                                setState(() => _primaryPhoneIndex = index),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              height: 44,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(
                                color: isPrimary
                                    ? AppColors.primary.withValues(alpha: 0.12)
                                    : (isDark
                                        ? Colors.white.withValues(alpha: 0.04)
                                        : Colors.grey.withValues(alpha: 0.08)),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isPrimary
                                      ? AppColors.primary
                                      : (isDark
                                          ? Colors.white10
                                          : Colors.black12),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isPrimary
                                        ? LucideIcons.checkCircle2
                                        : LucideIcons.circle,
                                    size: 14,
                                    color: isPrimary
                                        ? AppColors.primary
                                        : Colors.grey,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    isPrimary ? 'Primary' : 'Make Primary',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: isPrimary
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      color: isPrimary
                                          ? AppColors.primary
                                          : (isDark
                                              ? Colors.white70
                                              : Colors.black87),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (_phoneControllers.length > 1) ...[
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: 'Remove Phone',
                            icon: const Icon(LucideIcons.trash2,
                                size: 16, color: AppColors.error),
                            onPressed: () => _removePhoneField(index),
                          ),
                        ],
                      ],
                    ),
                  );
                }),

                if (_phoneControllers.length < 5)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: TextButton.icon(
                      onPressed: _addPhoneField,
                      icon: const Icon(LucideIcons.plus, size: 14),
                      label: const Text('Add another number',
                          style: TextStyle(fontSize: 12)),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 0),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),

                // ── Row 3: Email & Preferred Contact Method ─────────
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildFormField(
                        label: 'Email Address',
                        controller: _emailC,
                        icon: LucideIcons.mail,
                        hint: 'e.g. client@company.com',
                        isDark: isDark,
                        keyboardType: TextInputType.emailAddress,
                        errorText: _emailError,
                        onChanged: (_) {
                          if (_emailError != null) {
                            setState(() => _emailError = null);
                          }
                          if (_contactRequirementError != null) {
                            setState(() => _contactRequirementError = null);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: AppCompactDropdown<String>(
                        label: 'Preferred Contact Method',
                        value: _preferredContactMethod,
                        items: _preferredContactMethods,
                        itemLabel: (v) => v,
                        onChanged: (v) =>
                            setState(() => _preferredContactMethod = v),
                        isDark: isDark,
                        hint: 'Select method',
                        prefixIcon: LucideIcons.messageSquare,
                      ),
                    ),
                  ],
                ),

                if (_contactRequirementError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.alertCircle,
                            size: 13, color: AppColors.error),
                        const SizedBox(width: 5),
                        Text(
                          _contactRequirementError!,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),

                // ── Row 4: Lead Source & Assignment Radio ───────────
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AppCompactDropdown<String>(
                        label: 'Lead Source',
                        value: _source,
                        items: _sources,
                        itemLabel: (v) => v,
                        onChanged: (v) => setState(() => _source = v),
                        isDark: isDark,
                        prefixIcon: LucideIcons.globe,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Assignment Mode',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: labelColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 44,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF0F172A)
                                  : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.10)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _assignmentRadio(
                                    'Myself',
                                    'myself',
                                    isDark,
                                  ),
                                ),
                                Expanded(
                                  child: _assignmentRadio(
                                    'Employee',
                                    'employee',
                                    isDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Assignment Details (If employee) ────────────────
                if (_assignmentMode == 'employee') ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: AppCompactDropdown<EmployeeModel>(
                          label: 'Assign to Employee *',
                          value: employees
                              .where((e) => e.name == _assignedEmployeeName)
                              .firstOrNull,
                          items: employees,
                          itemLabel: (emp) => emp.name,
                          subtitleBuilder: (emp) {
                            final count = projects
                                .where((p) =>
                                    p.managerId == emp.id ||
                                    p.teamMembers.contains(emp.name) ||
                                    p.members
                                        .any((m) => m.employeeId == emp.id))
                                .length;
                            return '${emp.department} • $count active projects';
                          },
                          onChanged: (emp) {
                            setState(() {
                              _assignedEmployeeName = emp.name;
                              _assignedEmployeeId = emp.employeeId;
                            });
                          },
                          isDark: isDark,
                          prefixIcon: LucideIcons.user,
                          hint: 'Select employee',
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: _buildFormField(
                          label: 'Assignment Note',
                          controller: _assignmentNoteC,
                          icon: LucideIcons.stickyNote,
                          hint: 'e.g. Please share proposal on WhatsApp',
                          isDark: isDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.20),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.userCheck,
                            size: 16, color: AppColors.primary),
                        const SizedBox(width: 10),
                        Text(
                          'Assigned Handler: $currentUserName (You)',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // ── Expandable: More Details (Requirement & Expected Date) ──
                InkWell(
                  onTap: () =>
                      setState(() => _showMoreDetails = !_showMoreDetails),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Text(
                          'Additional Lead Options',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          _showMoreDetails
                              ? LucideIcons.chevronUp
                              : LucideIcons.chevronDown,
                          size: 15,
                          color: AppColors.primary,
                        ),
                      ],
                    ),
                  ),
                ),

                if (_showMoreDetails) ...[
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: AppCompactDropdown<String>(
                          label: 'Requirement Type',
                          value: _requirementType,
                          items: _requirementTypes,
                          itemLabel: (v) => v,
                          onChanged: (v) =>
                              setState(() => _requirementType = v),
                          isDark: isDark,
                          hint: 'Select type (Optional)',
                          prefixIcon: LucideIcons.layers,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Expected Decision Date',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: labelColor,
                              ),
                            ),
                            const SizedBox(height: 6),
                            InkWell(
                              onTap: () async {
                                final date = await showDatePicker(
                                  context: context,
                                  initialDate: _expectedCompletionDate ??
                                      DateTime.now()
                                          .add(const Duration(days: 7)),
                                  firstDate: DateTime.now(),
                                  lastDate: DateTime.now()
                                      .add(const Duration(days: 365)),
                                );
                                if (date != null) {
                                  setState(
                                      () => _expectedCompletionDate = date);
                                }
                              },
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                height: 44,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF0F172A)
                                      : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.10)
                                        : const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(LucideIcons.calendarCheck,
                                        size: 16, color: AppColors.primary),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        _expectedCompletionDate != null
                                            ? DateFormat('dd MMM yyyy').format(
                                                _expectedCompletionDate!)
                                            : 'Select date',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: _expectedCompletionDate != null
                                              ? (isDark
                                                  ? Colors.white
                                                  : const Color(0xFF0F172A))
                                              : (isDark
                                                  ? Colors.white38
                                                  : Colors.grey.shade500),
                                        ),
                                      ),
                                    ),
                                    if (_expectedCompletionDate != null)
                                      GestureDetector(
                                        onTap: () => setState(() =>
                                            _expectedCompletionDate = null),
                                        child: const Icon(LucideIcons.x,
                                            size: 15, color: Colors.grey),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 24),

                // ── Action Buttons ──────────────────────────────────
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
                            : (isEdit ? 'Save Changes' : 'Add Lead'),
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

  Widget _assignmentRadio(String title, String value, bool isDark) {
    final isSelected = _assignmentMode == value;
    return InkWell(
      onTap: () => setState(() => _assignmentMode = value),
      borderRadius: BorderRadius.circular(6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isSelected ? LucideIcons.circleDot : LucideIcons.circle,
            size: 15,
            color: isSelected
                ? AppColors.primary
                : (isDark ? Colors.white38 : Colors.grey.shade500),
          ),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
              color: isSelected
                  ? (isDark ? Colors.white : const Color(0xFF0F172A))
                  : (isDark ? Colors.white60 : const Color(0xFF64748B)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormField({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    required bool isDark,
    String? hint,
    String? prefixText,
    String? errorText,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
    List<TextInputFormatter>? inputFormatters,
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
        _buildTextField(
          controller: controller,
          icon: icon,
          isDark: isDark,
          hint: hint,
          prefixText: prefixText,
          errorText: errorText,
          keyboardType: keyboardType,
          onChanged: onChanged,
          inputFormatters: inputFormatters,
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required IconData icon,
    required bool isDark,
    String? hint,
    String? prefixText,
    String? errorText,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      style: TextStyle(
        fontSize: 13.5,
        color: isDark ? Colors.white : const Color(0xFF0F172A),
      ),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        hintText: hint,
        hintStyle: TextStyle(
          fontSize: 12.5,
          color: isDark ? Colors.white24 : Colors.grey.shade400,
        ),
        prefixText: prefixText,
        prefixStyle: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white70 : const Color(0xFF334155),
        ),
        errorText: errorText,
        errorStyle: const TextStyle(fontSize: 11, color: AppColors.error),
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
    );
  }
}
