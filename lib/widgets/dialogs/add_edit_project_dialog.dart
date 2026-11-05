import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/inquiry_model.dart';
import '../../models/project_model.dart';
import '../../providers/employees_provider.dart';
import '../../providers/inquiry_provider.dart';
import '../../providers/projects_provider.dart';
import '../../theme/app_colors.dart';
import '../../utils/workspace_utils.dart';
import '../common/custom_overlay_dropdown.dart';

const List<String> _projectStatuses = ['Pending', 'Running', 'Done'];

/// Opens the canonical Add / Edit Project dialog.
/// Uses the authoritative [projectsProvider.notifier.addProject] pipeline
/// and supports optional Lead / Inquiry association.
///
/// Pass [prefillLead] to auto-fill all fields from a lead (Convert to Project flow).
/// [onProjectCreated] is called with the new project after successful creation.
Future<void> showAddEditProjectDialog(
  BuildContext context, {
  ProjectModel? existing,
  InquiryModel? prefillLead,
  void Function(ProjectModel created)? onProjectCreated,
}) async {
  return showWorkspaceDialog<void>(
    context: context,
    builder: (ctx) => _AddEditProjectDialogContent(
      existing: existing,
      prefillLead: prefillLead,
      onProjectCreated: onProjectCreated,
    ),
  );
}

class _AddEditProjectDialogContent extends ConsumerStatefulWidget {
  final ProjectModel? existing;
  final InquiryModel? prefillLead;
  final void Function(ProjectModel created)? onProjectCreated;

  const _AddEditProjectDialogContent({
    this.existing,
    this.prefillLead,
    this.onProjectCreated,
  });

  @override
  ConsumerState<_AddEditProjectDialogContent> createState() =>
      _AddEditProjectDialogContentState();
}

class _AddEditProjectDialogContentState
    extends ConsumerState<_AddEditProjectDialogContent> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameC;
  late final TextEditingController _clientC;
  late final TextEditingController _companyC;
  late final TextEditingController _budgetC;
  late final TextEditingController _descC;

  String? _selectedManagerId;
  String? _selectedManagerName;
  String? _selectedLeadId;
  late String _status;
  late String _priority;
  late DateTime _deadline;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    final lead = widget.prefillLead;

    // Prefill from existing project (edit mode)
    _nameC = TextEditingController(
      text: p?.projectName ?? lead?.projectName ?? '',
    );
    _clientC = TextEditingController(
      text: p?.clientName ?? lead?.clientName ?? '',
    );
    _companyC = TextEditingController(
      text: p?.companyName ?? lead?.companyName ?? '',
    );
    _budgetC = TextEditingController(
      text: p != null && p.budget > 0
          ? p.budget.toStringAsFixed(0)
          : (lead != null && lead.budget > 0
              ? lead.budget.toStringAsFixed(0)
              : (lead != null && lead.quotedBudget > 0
                  ? lead.quotedBudget.toStringAsFixed(0)
                  : '')),
    );
    // Prefill description: requirements first, then details
    final leadDesc = lead != null
        ? ((lead.requirements ?? '').trim().isNotEmpty
            ? lead.requirements!
            : lead.details)
        : '';
    _descC = TextEditingController(
      text: p?.description ?? leadDesc,
    );

    _selectedManagerId = p?.managerId;
    _selectedManagerName = p?.manager;
    // If coming from lead conversion, pre-select the lead
    _selectedLeadId = p?.leadId ?? lead?.id;
    _status = p?.status ?? 'Pending';
    _priority = p?.priority ?? lead?.priority ?? 'Medium';
    _deadline = p?.deadline ?? DateTime.now().add(const Duration(days: 30));
  }

  @override
  void dispose() {
    _nameC.dispose();
    _clientC.dispose();
    _companyC.dispose();
    _budgetC.dispose();
    _descC.dispose();
    super.dispose();
  }

  void _onLeadSelected(InquiryModel? lead) {
    if (lead == null) {
      setState(() => _selectedLeadId = null);
      return;
    }

    setState(() {
      _selectedLeadId = lead.id;

      // Safely prefill empty fields only
      if (_nameC.text.trim().isEmpty && lead.projectName.isNotEmpty) {
        _nameC.text = lead.projectName;
      }
      if (_clientC.text.trim().isEmpty && lead.clientName.isNotEmpty) {
        _clientC.text = lead.clientName;
      }
      if (_companyC.text.trim().isEmpty && lead.companyName.isNotEmpty) {
        _companyC.text = lead.companyName;
      }
      if (_budgetC.text.trim().isEmpty && lead.budget > 0) {
        _budgetC.text = lead.budget.toStringAsFixed(0);
      }
      if (_descC.text.trim().isEmpty) {
        final details = lead.details.trim();
        final reqs = (lead.requirements ?? '').trim();
        if (details.isNotEmpty) {
          _descC.text = details;
        } else if (reqs.isNotEmpty) {
          _descC.text = reqs;
        }
      }
    });
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    try {
      final project = ProjectModel(
        id: widget.existing?.id ?? '',
        projectName: _nameC.text.trim(),
        clientName: _clientC.text.trim(),
        companyName: _companyC.text.trim(),
        managerId: _selectedManagerId,
        manager: _selectedManagerName ?? 'Unassigned',
        leadId: _selectedLeadId,
        budget: double.tryParse(_budgetC.text.replaceAll(',', '')) ?? 0.0,
        startDate: widget.existing?.startDate ?? DateTime.now(),
        deadline: _deadline,
        status: _status,
        priority: _priority,
        description: _descC.text.trim(),
        progress: widget.existing?.progress ?? 0.0,
        createdAt: widget.existing?.createdAt ?? DateTime.now(),
      );

      if (widget.existing == null) {
        final created = await ref.read(projectsProvider.notifier).addProject(project);
        if (mounted) {
          navigator.pop();
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Project created successfully'),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
            ),
          );
          // Notify caller (e.g. leads screen) with the created project
          widget.onProjectCreated?.call(created);
        }
      } else {
        await ref
            .read(projectsProvider.notifier)
            .updateProject(project.id, project.toUpdateJson());
        if (mounted) {
          navigator.pop();
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Project updated successfully'),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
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
    final dateFmt = DateFormat('dd MMM yyyy');

    final surfaceBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final labelColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

    // Watch providers for leads and employees
    final leadsState = ref.watch(leadsProvider);
    final allLeads = leadsState.leads;
    final employees = ref.watch(employeesProvider);

    // Build unique employees map
    final uniqueEmployees = <String, EmployeeModel>{};
    for (final e in employees) {
      if (e.name.isNotEmpty) uniqueEmployees[e.name] = e;
    }
    final managerItems = uniqueEmployees.keys.toList();
    if (_selectedManagerName != null &&
        _selectedManagerName!.isNotEmpty &&
        !uniqueEmployees.containsKey(_selectedManagerName)) {
      managerItems.insert(0, _selectedManagerName!);
    }
    final effectiveManagerValue = (_selectedManagerName != null &&
            _selectedManagerName!.isNotEmpty &&
            managerItems.contains(_selectedManagerName))
        ? _selectedManagerName
        : (managerItems.isNotEmpty ? managerItems.first : null);

    // Build Leads selector items (Default: No Lead)
    const noLeadOption = 'No Lead / Direct Client';
    final leadMap = <String, InquiryModel>{};
    for (final l in allLeads) {
      final leadLabel = l.companyName.isNotEmpty
          ? '${l.clientName} (${l.companyName})'
          : l.clientName;
      leadMap[leadLabel] = l;
    }
    final leadOptionLabels = [noLeadOption, ...leadMap.keys];

    String effectiveLeadOption = noLeadOption;
    if (_selectedLeadId != null && _selectedLeadId!.isNotEmpty) {
      for (final entry in leadMap.entries) {
        if (entry.value.id == _selectedLeadId) {
          effectiveLeadOption = entry.key;
          break;
        }
      }
    }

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
                        isEdit
                            ? LucideIcons.folderCheck
                            : LucideIcons.folderPlus,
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
                            isEdit ? 'Edit Project' : 'Create New Project',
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
                                ? 'Update project parameters and timeline'
                                : 'Configure deliverables, budget, and assigned team lead',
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

                // ── Section 1: Basic Information ──────────────────
                _sectionHeader('Basic Information', isDark),
                const SizedBox(height: 10),

                // Optional Lead Selector
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Associated Lead (Optional)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: labelColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    CustomOverlayDropdown<String>(
                      label: '',
                      hint: 'Select Associated Lead',
                      value: effectiveLeadOption,
                      items: leadOptionLabels,
                      itemLabel: (v) => v,
                      prefixIcon: LucideIcons.userCheck,
                      isDark: isDark,
                      height: 44,
                      borderRadius: BorderRadius.circular(10),
                      onChanged: (val) {
                        if (val == noLeadOption) {
                          _onLeadSelected(null);
                        } else {
                          final selectedLead = leadMap[val];
                          _onLeadSelected(selectedLead);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                _buildFormField(
                  label: 'Project Name *',
                  controller: _nameC,
                  icon: LucideIcons.folder,
                  isDark: isDark,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 14),

                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildFormField(
                        label: 'Client Name *',
                        controller: _clientC,
                        icon: LucideIcons.user,
                        isDark: isDark,
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildFormField(
                        label: 'Company Name',
                        controller: _companyC,
                        icon: LucideIcons.building,
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // ── Section 2: Management & Budget ─────────────────
                _sectionHeader('Management & Milestones', isDark),
                const SizedBox(height: 10),

                // Project Manager
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Project Manager',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: labelColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    CustomOverlayDropdown<String>(
                      label: '',
                      hint: 'Select Project Manager',
                      value: effectiveManagerValue,
                      items: managerItems,
                      itemLabel: (v) {
                        if (v == _selectedManagerName &&
                            !uniqueEmployees.containsKey(v)) {
                          return '$v (Current)';
                        }
                        final e = uniqueEmployees[v];
                        if (e != null) {
                          return '${e.name} (${e.designation.isNotEmpty ? e.designation : e.role})';
                        }
                        return v;
                      },
                      prefixIcon: LucideIcons.userCheck,
                      isDark: isDark,
                      height: 44,
                      borderRadius: BorderRadius.circular(10),
                      onChanged: (v) {
                        final emp = uniqueEmployees[v];
                        setState(() {
                          _selectedManagerName = v;
                          if (emp != null) {
                            _selectedManagerId = emp.employeeId.isNotEmpty
                                ? emp.employeeId
                                : emp.id;
                          }
                        });
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildFormField(
                        label: 'Budget (₹) *',
                        controller: _budgetC,
                        icon: LucideIcons.indianRupee,
                        isDark: isDark,
                        keyboardType: TextInputType.number,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Required';
                          final num = double.tryParse(v.replaceAll(',', ''));
                          if (num == null || num < 0) return 'Invalid budget';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Deadline *',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: labelColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          InkWell(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _deadline,
                                firstDate: DateTime.now().subtract(
                                  const Duration(days: 365),
                                ),
                                lastDate: DateTime.now().add(
                                  const Duration(days: 3650),
                                ),
                              );
                              if (picked != null) {
                                setState(() => _deadline = picked);
                              }
                            },
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              height: 44,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 14),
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
                                  Icon(
                                    LucideIcons.calendar,
                                    size: 16,
                                    color: isDark
                                        ? Colors.white54
                                        : const Color(0xFF64748B),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    dateFmt.format(_deadline),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF0F172A),
                                    ),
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
                const SizedBox(height: 14),

                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Status',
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
                      items: _projectStatuses,
                      itemLabel: (v) => v,
                      prefixIcon: LucideIcons.activity,
                      isDark: isDark,
                      height: 44,
                      borderRadius: BorderRadius.circular(10),
                      onChanged: (v) {
                        setState(() => _status = v);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Description ────────────────────────────────────
                _buildFormField(
                  label: 'Project Description & Objectives',
                  controller: _descC,
                  icon: LucideIcons.fileText,
                  isDark: isDark,
                  multiLine: true,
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
                              isEdit ? LucideIcons.check : LucideIcons.save,
                              size: 16,
                              color: isDark
                                  ? AppColors.primaryLight
                                  : AppColors.primary,
                            ),
                      label: Text(
                        _isSaving
                            ? 'Saving...'
                            : (isEdit ? 'Save Changes' : 'Create Project'),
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

  Widget _sectionHeader(String title, bool isDark) {
    return Row(
      children: [
        Text(
          title.toUpperCase(),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 1,
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFE2E8F0),
          ),
        ),
      ],
    );
  }

  Widget _buildFormField({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    required bool isDark,
    bool multiLine = false,
    TextInputType? keyboardType,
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
          maxLines: multiLine ? 3 : 1,
          keyboardType: keyboardType,
          validator: validator,
          style: TextStyle(
            fontSize: 13.5,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor:
                isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
            prefixIcon: Padding(
              padding: EdgeInsets.only(bottom: multiLine ? 24.0 : 0.0),
              child: Icon(
                icon,
                size: 16,
                color: isDark ? Colors.white54 : const Color(0xFF64748B),
              ),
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
}
