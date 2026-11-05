import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../models/project_model.dart';
import '../../models/project_task_model.dart';
import '../../providers/employees_provider.dart';
import '../../providers/project_task_provider.dart';
import '../../theme/app_colors.dart';
import '../../utils/workspace_utils.dart';
import '../common/custom_overlay_dropdown.dart';

void showAddProjectTaskDialog(
  BuildContext context,
  bool isDark,
  ProjectModel project,
  String employeeName,
  String employeeId,
) {
  showWorkspaceDialog(
    context: context,
    builder: (ctx) => ModernAddProjectTaskDialog(
      project: project,
      isDark: isDark,
      employeeName: employeeName,
      employeeId: employeeId,
    ),
  );
}

void showEditProjectTaskDialog(
  BuildContext context,
  bool isDark,
  ProjectModel project,
  String employeeName,
  String employeeId,
  ProjectTask task,
) {
  showWorkspaceDialog(
    context: context,
    builder: (ctx) => ModernAddProjectTaskDialog(
      project: project,
      isDark: isDark,
      employeeName: employeeName,
      employeeId: employeeId,
      initialTask: task,
    ),
  );
}

// ─── Modern Redesigned Add / Edit Task Dialog (Linear SaaS Grade) ───
class ModernAddProjectTaskDialog extends ConsumerStatefulWidget {
  final ProjectModel project;
  final bool isDark;
  final String employeeName;
  final String employeeId;
  final ProjectTask? initialTask;

  const ModernAddProjectTaskDialog({
    super.key,
    required this.project,
    required this.isDark,
    required this.employeeName,
    required this.employeeId,
    this.initialTask,
  });

  @override
  ConsumerState<ModernAddProjectTaskDialog> createState() =>
      _ModernAddProjectTaskDialogState();
}

class _ModernAddProjectTaskDialogState
    extends ConsumerState<ModernAddProjectTaskDialog> {
  late final TextEditingController _codeC;
  final TextEditingController _titleC = TextEditingController();
  final TextEditingController _descC = TextEditingController();
  final FocusNode _titleFocusNode = FocusNode();
  final FocusNode _descFocusNode = FocusNode();

  String _issueType = 'Task'; // Task, Feature, Bug, Story
  final String _priority = 'Medium'; // Low, Medium, High, Urgent
  String _status = 'Pending'; // Pending, In Progress
  late String _assignedName;
  late String _assignedTo;
  late DateTime _dueDate;
  final Set<String> _selectedTags = {};
  final List<TextEditingController> _checklist = [];
  final List<bool> _checklistDone = [];
  bool _createAnother = false;
  bool _isSubmitting = false;
  String? _titleError;

  static const List<String> _defaultTags = [
    '🎨 UI/UX',
    '💻 Frontend',
    '⚙️ Backend',
    '🔌 API',
    '🚀 DevOps',
    '🧪 QA/Test',
    '📱 Mobile',
    '📄 Docs',
  ];
  late List<String> _availableTags;

  void _parseChecklistFromDesc(String desc) {
    if (desc.isEmpty) return;
    final lines = desc.split('\n');
    bool inChecklist = false;
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.toLowerCase().contains('### checklist') || line.toLowerCase().startsWith('checklist:')) {
        inChecklist = true;
        continue;
      }
      if (inChecklist) {
        if (line.isEmpty) continue;
        final match = RegExp(r'^-\s*\[([ xX])\]\s*(.*)$').firstMatch(line);
        if (match != null) {
          final isDone = match.group(1)!.trim().toLowerCase() == 'x';
          final text = match.group(2)!.trim();
          _checklist.add(TextEditingController(text: text));
          _checklistDone.add(isDone);
        } else if (line.startsWith('#') || line.toLowerCase().startsWith('tags:')) {
          break;
        }
      }
    }
  }

  void _parseTagsFromDesc(String desc) {
    if (desc.isEmpty) return;
    final match = RegExp(r'(?:^|\n)\s*Tags:\s*([^\n]+)', caseSensitive: false).firstMatch(desc);
    if (match != null) {
      final tagsLine = match.group(1)!.trim();
      final tagTokens = RegExp(r'#([A-Za-z0-9_\-]+)').allMatches(tagsLine);
      for (final m in tagTokens) {
        final token = m.group(1)!;
        final matchedTag = _matchAvailableTag(token);
        _selectedTags.add(matchedTag);
        if (!_availableTags.contains(matchedTag)) {
          _availableTags.add(matchedTag);
        }
      }
    }
  }

  String _matchAvailableTag(String token) {
    final cleanToken = token.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toLowerCase();
    for (final tag in _availableTags) {
      final cleanTag = tag.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toLowerCase();
      if (cleanTag == cleanToken) {
        return tag;
      }
    }
    return '#$token';
  }

  String _cleanDescription(String desc) {
    if (desc.isEmpty) return '';
    final lines = desc.split('\n');
    final cleanLines = <String>[];
    bool skipping = false;
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.toLowerCase().startsWith('### checklist') || trimmed.toLowerCase().startsWith('checklist:')) {
        skipping = true;
        continue;
      }
      if (trimmed.toLowerCase().startsWith('tags:')) {
        skipping = true;
        continue;
      }
      if (skipping) {
        if (trimmed.startsWith('- [') || trimmed.isEmpty) {
          continue;
        } else {
          skipping = false;
        }
      }
      cleanLines.add(line);
    }
    return cleanLines.join('\n').trim();
  }

  @override
  void initState() {
    super.initState();
    _availableTags = List.from(_defaultTags);
    final editTask = widget.initialTask;
    if (editTask != null) {
      final match = RegExp(r'^\[([A-Za-z0-9_\-#]+)\]\s*').firstMatch(editTask.title);
      final key = match != null ? match.group(1)! : 'TASK-${editTask.id}';
      final clean = match != null ? editTask.title.substring(match.end).trim() : editTask.title;
      _codeC = TextEditingController(text: key);
      _titleC.text = clean;
      _descC.text = _cleanDescription(editTask.description);
      _parseChecklistFromDesc(editTask.description);
      _parseTagsFromDesc(editTask.description);
      _assignedName = editTask.assignedEmployeeName ?? (editTask.assignedTo.isNotEmpty ? editTask.assignedTo : widget.employeeName);
      _assignedTo = editTask.assignedTo.isNotEmpty ? editTask.assignedTo : widget.employeeId;
      _dueDate = editTask.dueDate ?? DateTime.now().add(const Duration(days: 7));
      _status = editTask.status;
    } else {
      _codeC = TextEditingController(text: 'TASK-${widget.project.tasks.length + 1}');
      _assignedName = widget.employeeName;
      _assignedTo = widget.employeeId;
      _dueDate = DateTime.now().add(const Duration(days: 7));
    }

    // Auto-focus the Task Title input when dialog opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _titleFocusNode.requestFocus();
      }
    });
  }

  void _addCustomTag(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return;
    final tag = clean.startsWith('#') || clean.contains(RegExp(r'[\u{1F300}-\u{1F9FF}]', unicode: true))
        ? clean
        : '🏷️ $clean';
    setState(() {
      if (!_availableTags.contains(tag)) {
        _availableTags.add(tag);
      }
      _selectedTags.add(tag);
    });
  }

  void _showAddCustomTagDialog() {
    final customTagController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(LucideIcons.tag, size: 18, color: AppColors.primary),
              SizedBox(width: 8),
              Text('Add Custom Category / Tag', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            ],
          ),
          content: TextField(
            controller: customTagController,
            autofocus: true,
            decoration: _inputDecoration(
              isDark: widget.isDark,
              hint: 'e.g. 🔒 Security, Database, Marketing...',
              prefixIcon: LucideIcons.hash,
            ),
            onSubmitted: (val) {
              _addCustomTag(val);
              Navigator.pop(ctx);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                _addCustomTag(customTagController.text);
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: widget.isDark
                    ? const Color(0xFF0F172A)
                    : const Color(0xFFF1F5F9),
                foregroundColor:
                    widget.isDark ? AppColors.primaryLight : AppColors.primary,
                side: BorderSide(
                  color: widget.isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFE2E8F0),
                ),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999)),
                elevation: 0,
              ),
              child: Text(
                'Add Tag',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: widget.isDark ? AppColors.primaryLight : AppColors.primary,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    _codeC.dispose();
    _titleC.dispose();
    _descC.dispose();
    _titleFocusNode.dispose();
    _descFocusNode.dispose();
    for (final c in _checklist) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() => _dueDate = picked);
    }
  }

  String _getInitials(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return 'U';
    final parts = clean.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return clean[0].toUpperCase();
  }

  Future<void> _submitTask() async {
    final rawTitle = _titleC.text.trim();
    if (rawTitle.isEmpty) {
      setState(() => _titleError = 'Please enter a task title');
      return;
    }
    setState(() {
      _titleError = null;
      _isSubmitting = true;
    });

    final code = _codeC.text.trim();
    final issueTypePrefix = _issueType != 'Task' ? '[$_issueType] ' : '';
    final fullTitle = code.isNotEmpty ? '[$code] $issueTypePrefix$rawTitle' : '$issueTypePrefix$rawTitle';

    String finalDesc = _cleanDescription(_descC.text.trim());
    final List<String> checklistLines = [];
    for (int i = 0; i < _checklist.length; i++) {
      final text = _checklist[i].text.trim();
      if (text.isNotEmpty) {
        final isDone = i < _checklistDone.length && _checklistDone[i];
        checklistLines.add(isDone ? '- [x] $text' : '- [ ] $text');
      }
    }
    if (checklistLines.isNotEmpty) {
      if (finalDesc.isNotEmpty) finalDesc += '\n\n';
      finalDesc += '### Checklist:\n${checklistLines.join('\n')}';
    }
    if (_selectedTags.isNotEmpty) {
      if (finalDesc.isNotEmpty) finalDesc += '\n\n';
      finalDesc += 'Tags: ${_selectedTags.map((t) => '#${t.replaceAll(RegExp(r"[^A-Za-z0-9]"), "")}').join(" ")}';
    }

    try {
      if (widget.initialTask != null) {
        await ref.read(projectTasksProvider.notifier).updateTask(
          taskId: widget.initialTask!.id,
          title: fullTitle,
          description: finalDesc,
          assignedTo: _assignedTo,
          assignedEmployeeName: _assignedName,
          dueDate: _dueDate,
        );
        ref.invalidate(projectScopedTasksProvider(widget.project.id));

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(LucideIcons.checkCircle2, color: Colors.white, size: 18),
                  const SizedBox(width: 10),
                  Expanded(child: Text("Task '$rawTitle' updated successfully!")),
                ],
              ),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 3),
            ),
          );
          Navigator.pop(context);
        }
        return;
      }

      await ref.read(projectTasksProvider.notifier).addTask(
        projectId: widget.project.id,
        title: fullTitle,
        description: finalDesc,
        assignedTo: _assignedTo,
        assignedEmployeeName: _assignedName,
        priority: _priority,
        dueDate: _dueDate,
        status: _status,
      );
      ref.invalidate(projectScopedTasksProvider(widget.project.id));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(LucideIcons.checkCircle2, color: Colors.white, size: 18),
                const SizedBox(width: 10),
                Expanded(child: Text("Task '$rawTitle' created successfully!")),
              ],
            ),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
      }

      if (_createAnother && mounted) {
        setState(() {
          _isSubmitting = false;
          _titleC.clear();
          _descC.clear();
          for (final c in _checklist) {
            c.dispose();
          }
          _checklist.clear();
          _checklistDone.clear();
          final match = RegExp(r'\d+').firstMatch(_codeC.text);
          final currentNum = match != null ? int.tryParse(match.group(0)!) ?? 1 : 1;
          _codeC.text = 'TASK-${currentNum + 1}';
        });
      } else {
        if (mounted) Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error creating task: $e"),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  TextStyle _labelStyle(bool isDark) {
    return TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.6,
      color: isDark ? Colors.white54 : const Color(0xFF64748B),
    );
  }

  InputDecoration _inputDecoration({
    required bool isDark,
    IconData? prefixIcon,
    String? hint,
    String? errorText,
    EdgeInsetsGeometry? contentPadding,
    BorderRadius? borderRadius,
  }) {
    final effectiveRadius = borderRadius ?? BorderRadius.circular(24);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0).withValues(alpha: 0.65);

    return InputDecoration(
      isDense: true,
      hintText: hint,
      errorText: errorText,
      hintStyle: TextStyle(
        fontSize: 12.5,
        color: isDark ? Colors.white30 : const Color(0xFF94A3B8),
      ),
      prefixIcon: prefixIcon != null
          ? Icon(prefixIcon, size: 15, color: isDark ? Colors.white54 : const Color(0xFF64748B))
          : null,
      prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      filled: true,
      fillColor: isDark
          ? const Color(0xFF0F172A).withValues(alpha: 0.5)
          : const Color(0xFFF8FAFC),
      contentPadding: contentPadding ?? const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: effectiveRadius,
        borderSide: BorderSide(
          color: borderColor,
          width: 0.75,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: effectiveRadius,
        borderSide: BorderSide(
          color: borderColor,
          width: 0.75,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: effectiveRadius,
        borderSide: const BorderSide(
          color: AppColors.primary,
          width: 1.2,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: effectiveRadius,
        borderSide: const BorderSide(color: AppColors.error, width: 0.75),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: effectiveRadius,
        borderSide: const BorderSide(color: AppColors.error, width: 1.2),
      ),
    );
  }

  Widget _buildIssueTypePill(String type, IconData icon, Color color, bool isDark) {
    final isSelected = _issueType == type;
    final unselectedBorderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0).withValues(alpha: 0.65);
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _issueType = type),
        borderRadius: BorderRadius.circular(24),
        focusColor: color.withValues(alpha: isDark ? 0.3 : 0.15),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? color.withValues(alpha: isDark ? 0.12 : 0.04)
                : (isDark ? const Color(0xFF0F172A).withValues(alpha: 0.4) : const Color(0xFFF8FAFC)),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isSelected ? color.withValues(alpha: isDark ? 0.55 : 0.38) : unselectedBorderColor,
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 13, color: isSelected ? color : (isDark ? Colors.white54 : const Color(0xFF64748B))),
              const SizedBox(width: 6),
              Text(
                type,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: isSelected ? color : (isDark ? Colors.white70 : const Color(0xFF475569)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickDatePill(String label, VoidCallback onTap, bool isDark) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      focusColor: AppColors.primary.withValues(alpha: isDark ? 0.3 : 0.15),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFE2E8F0).withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : const Color(0xFFE2E8F0).withValues(alpha: 0.6),
            width: 0.75,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white70 : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;

    // Load all employees created across the app
    final allEmployees = ref.watch(employeesProvider);
    final Map<String, String> assignableMembers = {};

    // 1. Current user always at top (Myself)
    assignableMembers[widget.employeeName] = widget.employeeId;

    // 2. Project assigned members
    for (final m in widget.project.members) {
      if (m.employeeName.trim().isNotEmpty) {
        assignableMembers[m.employeeName.trim()] = m.employeeId;
      }
    }
    for (final name in widget.project.teamMembers) {
      if (name.trim().isNotEmpty && !assignableMembers.containsKey(name.trim())) {
        assignableMembers[name.trim()] = name.trim();
      }
    }

    // 3. All created employees in company from database / API
    for (final emp in allEmployees) {
      final cleanName = emp.name.trim();
      if (cleanName.isNotEmpty && !assignableMembers.containsKey(cleanName)) {
        assignableMembers[cleanName] = emp.id.isNotEmpty ? emp.id : emp.employeeId;
      }
    }

    if (!assignableMembers.containsKey(_assignedName)) {
      assignableMembers[_assignedName] = _assignedTo;
    }

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (mounted) Navigator.pop(context);
        },
        const SingleActivator(LogicalKeyboardKey.enter, control: true): () {
          _submitTask();
        },
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): () {
          _submitTask();
        },
      },
      child: FocusScope(
        child: Dialog(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          elevation: 16,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Container(
            width: 580,
            constraints: BoxConstraints(
              maxWidth: 600,
              maxHeight: MediaQuery.of(context).size.height * 0.88,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ─── Header ──────────────────────────────────────────────
                Container(
                  padding: const EdgeInsets.fromLTRB(22, 18, 16, 16),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0F172A).withValues(alpha: 0.5)
                        : const Color(0xFFF8FAFC),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                    border: Border(
                      bottom: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : const Color(0xFFE2E8F0).withValues(alpha: 0.6),
                        width: 0.75,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.plusCircle,
                        color: isDark ? const Color(0xFF818CF8) : AppColors.primary,
                        size: 26,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Text(
                                  widget.initialTask != null ? 'Edit Task' : 'Add New Task',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(LucideIcons.folder, size: 10.5, color: AppColors.primary),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            widget.project.projectName,
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.primary,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Define requirements, assign team member and set timeline',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isDark ? Colors.white54 : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(LucideIcons.x, size: 18),
                        tooltip: 'Close',
                        style: IconButton.styleFrom(
                          foregroundColor: isDark ? Colors.white60 : const Color(0xFF64748B),
                          padding: const EdgeInsets.all(6),
                        ),
                      ),
                    ],
                  ),
                ),

                // ─── Scrollable Form Body ────────────────────────────────
                Flexible(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Issue Type Segmented Pills
                        Text('ISSUE TYPE', style: _labelStyle(isDark)),
                        const SizedBox(height: 7),
                        Row(
                          children: [
                            _buildIssueTypePill('Task', LucideIcons.checkSquare, AppColors.primary, isDark),
                            const SizedBox(width: 8),
                            _buildIssueTypePill('Feature', LucideIcons.zap, const Color(0xFF8B5CF6), isDark),
                            const SizedBox(width: 8),
                            _buildIssueTypePill('Bug', LucideIcons.bug, AppColors.error, isDark),
                            const SizedBox(width: 8),
                            _buildIssueTypePill('Story', LucideIcons.bookOpen, const Color(0xFF10B981), isDark),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // 2. Task Key + Title Row
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 115,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('TASK KEY', style: _labelStyle(isDark)),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: _codeC,
                                    textInputAction: TextInputAction.next,
                                    onSubmitted: (_) => _titleFocusNode.requestFocus(),
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                    decoration: _inputDecoration(
                                      isDark: isDark,
                                      prefixIcon: LucideIcons.hash,
                                      hint: 'TASK-1',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('TASK TITLE *', style: _labelStyle(isDark)),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: _titleC,
                                    focusNode: _titleFocusNode,
                                    textInputAction: TextInputAction.next,
                                    onSubmitted: (_) => _descFocusNode.requestFocus(),
                                    onChanged: (_) {
                                      if (_titleError != null) setState(() => _titleError = null);
                                    },
                                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                                    decoration: _inputDecoration(
                                      isDark: isDark,
                                      prefixIcon: LucideIcons.fileText,
                                      hint: 'e.g. Design responsive landing page mockup',
                                      errorText: _titleError,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // 3. Description Box
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('DESCRIPTION & REQUIREMENTS', style: _labelStyle(isDark)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _descC,
                              focusNode: _descFocusNode,
                              maxLines: 3,
                              style: const TextStyle(fontSize: 13),
                              decoration: _inputDecoration(
                                isDark: isDark,
                                prefixIcon: LucideIcons.alignLeft,
                                hint: 'Describe technical details, acceptance criteria, or links...',
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // 4. Mini Checklist / Subtasks Section
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(LucideIcons.listTodo, size: 13, color: isDark ? Colors.white60 : const Color(0xFF64748B)),
                                    const SizedBox(width: 6),
                                    Text('SUBTASKS / CHECKLIST (${_checklist.length})', style: _labelStyle(isDark)),
                                  ],
                                ),
                                InkWell(
                                  onTap: () => setState(() {
                                    _checklist.add(TextEditingController());
                                    _checklistDone.add(false);
                                  }),
                                  borderRadius: BorderRadius.circular(6),
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(LucideIcons.plus, size: 12, color: AppColors.primary),
                                        SizedBox(width: 4),
                                        Text('Add Item', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.primary)),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            AnimatedSize(
                              duration: const Duration(milliseconds: 240),
                              curve: Curves.easeOutCubic,
                              alignment: Alignment.topCenter,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_checklist.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    for (int i = 0; i < _checklist.length; i++)
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: 6),
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: isDark
                                                ? const Color(0xFF0F172A).withValues(alpha: 0.45)
                                                : const Color(0xFFF8FAFC),
                                            borderRadius: BorderRadius.circular(20),
                                            border: Border.all(
                                              color: isDark
                                                  ? Colors.white.withValues(alpha: 0.08)
                                                  : const Color(0xFFE2E8F0).withValues(alpha: 0.7),
                                              width: 0.75,
                                            ),
                                          ),
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                                          child: Row(
                                            children: [
                                              InkWell(
                                                onTap: () {
                                                  setState(() {
                                                    if (i < _checklistDone.length) {
                                                      _checklistDone[i] = !_checklistDone[i];
                                                    }
                                                  });
                                                },
                                                borderRadius: BorderRadius.circular(4),
                                                child: Padding(
                                                  padding: const EdgeInsets.all(2),
                                                  child: Icon(
                                                    (i < _checklistDone.length && _checklistDone[i])
                                                        ? LucideIcons.checkSquare
                                                        : LucideIcons.square,
                                                    size: 15,
                                                    color: (i < _checklistDone.length && _checklistDone[i])
                                                        ? AppColors.primary
                                                        : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: TextField(
                                                  controller: _checklist[i],
                                                  style: TextStyle(
                                                    fontSize: 12.5,
                                                    decoration: (i < _checklistDone.length && _checklistDone[i])
                                                        ? TextDecoration.lineThrough
                                                        : null,
                                                    color: (i < _checklistDone.length && _checklistDone[i])
                                                        ? (isDark ? Colors.white38 : const Color(0xFF94A3B8))
                                                        : null,
                                                  ),
                                                  decoration: InputDecoration(
                                                    isDense: true,
                                                    border: InputBorder.none,
                                                    enabledBorder: InputBorder.none,
                                                    focusedBorder: InputBorder.none,
                                                    hintText: 'e.g. Test on mobile viewports',
                                                    hintStyle: TextStyle(
                                                      fontSize: 12,
                                                      color: isDark ? Colors.white30 : const Color(0xFF94A3B8),
                                                    ),
                                                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                                                  ),
                                                  textInputAction: TextInputAction.next,
                                                  onSubmitted: (_) {
                                                    setState(() {
                                                      _checklist.add(TextEditingController());
                                                      _checklistDone.add(false);
                                                    });
                                                  },
                                                ),
                                              ),
                                              IconButton(
                                                icon: Icon(
                                                  LucideIcons.trash2,
                                                  size: 14,
                                                  color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                                                ),
                                                tooltip: 'Remove',
                                                padding: EdgeInsets.zero,
                                                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                                splashRadius: 14,
                                                onPressed: () => setState(() {
                                                  _checklist[i].dispose();
                                                  _checklist.removeAt(i);
                                                  if (i < _checklistDone.length) {
                                                    _checklistDone.removeAt(i);
                                                  }
                                                }),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // 5. Category & Tags Chips
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('CATEGORY & TAGS', style: _labelStyle(isDark)),
                                if (_availableTags.isNotEmpty)
                                  PopupMenuButton<String>(
                                    tooltip: 'Manage / Delete Tags',
                                    icon: Icon(
                                      LucideIcons.trash2,
                                      size: 13,
                                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                                    ),
                                    splashRadius: 14,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                                    itemBuilder: (ctx) => [
                                      PopupMenuItem<String>(
                                        enabled: false,
                                        height: 28,
                                        child: Text(
                                          'DELETE TAG OPTION',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                      ),
                                      ..._availableTags.map(
                                        (tag) => PopupMenuItem<String>(
                                          value: tag,
                                          height: 34,
                                          child: Row(
                                            children: [
                                              Icon(LucideIcons.trash2, size: 13, color: AppColors.error),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  tag,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                                                  ),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                    onSelected: (tag) {
                                      setState(() {
                                        _selectedTags.remove(tag);
                                        _availableTags.remove(tag);
                                      });
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text("Tag '$tag' deleted"),
                                          action: SnackBarAction(
                                            label: 'Undo',
                                            textColor: Colors.white,
                                            onPressed: () {
                                              setState(() {
                                                if (!_availableTags.contains(tag)) {
                                                  _availableTags.add(tag);
                                                }
                                                _selectedTags.add(tag);
                                              });
                                            },
                                          ),
                                          behavior: SnackBarBehavior.floating,
                                          duration: const Duration(seconds: 3),
                                        ),
                                      );
                                    },
                                  ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            Wrap(
                              spacing: 8,
                              runSpacing: 9,
                              children: [
                                ..._availableTags.map((tag) {
                                  final isSelected = _selectedTags.contains(tag);
                                  return InkWell(
                                    onTap: () {
                                      setState(() {
                                        if (isSelected) {
                                          _selectedTags.remove(tag);
                                        } else {
                                          _selectedTags.add(tag);
                                        }
                                      });
                                    },
                                    borderRadius: BorderRadius.circular(20),
                                    focusColor: AppColors.primary.withValues(alpha: isDark ? 0.3 : 0.15),
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 220),
                                      curve: Curves.easeOutCubic,
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? AppColors.primary.withValues(alpha: isDark ? 0.25 : 0.12)
                                            : (isDark ? const Color(0xFF0F172A).withValues(alpha: 0.6) : const Color(0xFFF1F5F9)),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: isSelected
                                              ? AppColors.primary
                                              : (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0).withValues(alpha: 0.65)),
                                          width: isSelected ? 1.0 : 0.75,
                                        ),
                                      ),
                                      child: Text(
                                        tag,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                          color: isSelected
                                              ? AppColors.primary
                                              : (isDark ? Colors.white70 : const Color(0xFF475569)),
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                                // + Add Custom Tag Chip
                                InkWell(
                                  onTap: _showAddCustomTagDialog,
                                  borderRadius: BorderRadius.circular(20),
                                  focusColor: AppColors.primary.withValues(alpha: isDark ? 0.3 : 0.15),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: Colors.transparent,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                                        width: 0.75,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          LucideIcons.plus,
                                          size: 12,
                                          color: isDark ? Colors.white70 : const Color(0xFF64748B),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Add Tag',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: isDark ? Colors.white70 : const Color(0xFF64748B),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // 6. 2-Column: Assignee & Due Date
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Assignee
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    height: 20,
                                    alignment: Alignment.centerLeft,
                                    child: Text('ASSIGNEE', style: _labelStyle(isDark)),
                                  ),
                                  const SizedBox(height: 6),
                                  CustomOverlayDropdown<String>(
                                    label: '',
                                    value: _assignedName,
                                    items: assignableMembers.keys.toList(),
                                    itemLabel: (name) => name == widget.employeeName ? '$name (Myself)' : name,
                                    height: 44,
                                    borderRadius: BorderRadius.circular(24),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF0F172A).withValues(alpha: 0.5)
                                          : const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(24),
                                      border: Border.all(
                                        color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0).withValues(alpha: 0.65),
                                        width: 0.75,
                                      ),
                                    ),
                                    leadingBuilder: (name) => Container(
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        color: AppColors.primary.withValues(alpha: 0.15),
                                        shape: BoxShape.circle,
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        _getInitials(name),
                                        style: const TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                                    isDark: isDark,
                                    onChanged: (v) {
                                      setState(() {
                                        _assignedName = v;
                                        _assignedTo = assignableMembers[v] ?? v;
                                      });
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 14),

                            // Due Date
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    height: 20,
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text('DUE DATE', style: _labelStyle(isDark)),
                                        Row(
                                          children: [
                                            _quickDatePill('+3d', () {
                                              setState(() => _dueDate = DateTime.now().add(const Duration(days: 3)));
                                            }, isDark),
                                            const SizedBox(width: 4),
                                            _quickDatePill('+7d', () {
                                              setState(() => _dueDate = DateTime.now().add(const Duration(days: 7)));
                                            }, isDark),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  InkWell(
                                    onTap: _pickDueDate,
                                    borderRadius: BorderRadius.circular(24),
                                    focusColor: AppColors.primary.withValues(alpha: isDark ? 0.25 : 0.1),
                                    child: Container(
                                      height: 44,
                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? const Color(0xFF0F172A).withValues(alpha: 0.5)
                                            : const Color(0xFFF8FAFC),
                                        borderRadius: BorderRadius.circular(24),
                                        border: Border.all(
                                          color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0).withValues(alpha: 0.65),
                                          width: 0.75,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(LucideIcons.calendar, size: 15, color: isDark ? Colors.white60 : Colors.grey.shade600),
                                          const SizedBox(width: 8),
                                          Text(
                                            DateFormat('dd MMM yyyy').format(_dueDate),
                                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                          ),
                                          const Spacer(),
                                          const Icon(LucideIcons.chevronDown, size: 14, color: Colors.grey),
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
                    ),
                  ),
                ),

                // ─── Footer Action Bar ───────────────────────────────────
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.transparent,
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
                    border: Border(
                      top: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : const Color(0xFFE2E8F0).withValues(alpha: 0.6),
                        width: 0.75,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      if (widget.initialTask == null)
                        // Create Another Task Checkbox (Keyboard Focusable)
                        InkWell(
                          onTap: () => setState(() => _createAnother = !_createAnother),
                          borderRadius: BorderRadius.circular(6),
                          focusColor: AppColors.primary.withValues(alpha: isDark ? 0.25 : 0.1),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: Checkbox(
                                    value: _createAnother,
                                    onChanged: (v) => setState(() => _createAnother = v ?? false),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                                    activeColor: AppColors.primary,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Create another task',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Cancel',
                              style: TextStyle(
                                color: isDark ? Colors.white60 : const Color(0xFF64748B),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'Esc',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? Colors.white54 : const Color(0xFF94A3B8),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        onPressed: _isSubmitting ? null : _submitTask,
                        icon: _isSubmitting
                            ? SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: isDark
                                      ? AppColors.primaryLight
                                      : AppColors.primary,
                                ),
                              )
                            : Icon(
                                widget.initialTask != null ? LucideIcons.check : LucideIcons.plus,
                                size: 15,
                                color: isDark
                                    ? AppColors.primaryLight
                                    : AppColors.primary,
                              ),
                        label: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.initialTask != null ? 'Save Changes' : 'Create Task',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: isDark
                                    ? AppColors.primaryLight
                                    : AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: widget.initialTask != null
                                    ? (isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.07))
                                    : (isDark ? AppColors.primaryLight.withValues(alpha: 0.2) : AppColors.primary.withValues(alpha: 0.12)),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'Ctrl+↵',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? AppColors.primaryLight
                                      : AppColors.primary,
                                ),
                              ),
                            ),
                          ],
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
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
