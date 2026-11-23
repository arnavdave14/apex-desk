import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/personal_note_model.dart';
import '../../providers/notes_provider.dart';

class NoteEditorDialog extends ConsumerStatefulWidget {
  final PersonalNoteModel? initialNote;
  final bool initialIsAlarm;
  final String? initialCategory;

  const NoteEditorDialog({
    super.key,
    this.initialNote,
    this.initialIsAlarm = false,
    this.initialCategory,
  });

  static Future<void> show(
    BuildContext context, {
    PersonalNoteModel? note,
    bool isAlarm = false,
    String? category,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => NoteEditorDialog(
        initialNote: note,
        initialIsAlarm: isAlarm,
        initialCategory: category,
      ),
    );
  }

  @override
  ConsumerState<NoteEditorDialog> createState() => _NoteEditorDialogState();
}

class _NoteEditorDialogState extends ConsumerState<NoteEditorDialog> {
  late TextEditingController _titleCtrl;
  late TextEditingController _contentCtrl;
  late TextEditingController _tagsCtrl;
  late String _category;
  late String _colorHex;
  late bool _isPinned;
  late bool _isCode;
  late String _codeLanguage;
  late bool _hasReminder;
  late DateTime? _reminderTime;
  late String _reminderPriority;
  bool _isSaving = false;

  final List<String> _categories = [
    'General',
    'Sticky',
    'Code',
    'Rock Task',
    'Meeting',
    'Personal',
    'Alarm',
  ];

  final List<String> _languages = [
    'dart',
    'python',
    'javascript',
    'sql',
    'html',
    'json',
    'bash',
  ];

  final List<String> _colors = [
    '#FEF08A', // Post-it Yellow
    '#FED7AA', // Peach
    '#BBF7D0', // Mint
    '#6366F1', // Indigo
    '#10B981', // Emerald
    '#F59E0B', // Amber
    '#EC4899', // Pink
    '#8B5CF6', // Purple
    '#06B6D4', // Cyan
    '#64748B', // Slate
  ];

  @override
  void initState() {
    super.initState();
    final n = widget.initialNote;
    final cat = n?.category ??
        (widget.initialIsAlarm ? 'Alarm' : (widget.initialCategory ?? 'General'));
    _titleCtrl = TextEditingController(text: n?.title ?? (cat == 'Sticky' ? 'Sticky Note' : ''));
    _contentCtrl = TextEditingController(text: n?.content ?? '');
    _tagsCtrl = TextEditingController(text: n?.tags ?? '');
    _category = cat;
    _colorHex = n?.colorHex ?? (cat == 'Sticky' ? '#FEF08A' : '#6366F1');
    _isPinned = n?.isPinned ?? false;
    _isCode = n?.isCode ?? false;
    _codeLanguage = n?.codeLanguage ?? 'dart';
    _hasReminder = n?.hasReminder ?? widget.initialIsAlarm;
    _reminderTime = n?.reminderTime ?? (widget.initialIsAlarm ? DateTime.now().add(const Duration(hours: 1)) : null);
    _reminderPriority = n?.reminderPriority ?? 'Normal';
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickReminderDateTime() async {
    final now = DateTime.now();
    final initialDate = _reminderTime ?? now.add(const Duration(hours: 1));

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initialDate),
    );
    if (pickedTime == null || !mounted) return;

    setState(() {
      _reminderTime = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
      _hasReminder = true;
    });
  }

  Future<void> _handleSave() async {
    final title = _titleCtrl.text.trim();
    final content = _contentCtrl.text;
    if (title.isEmpty && content.trim().isEmpty) {
      Navigator.of(context).pop();
      return;
    }

    setState(() => _isSaving = true);

    final note = (widget.initialNote ?? PersonalNoteModel(
      id: 0,
      userId: 0,
      title: title.isEmpty ? 'Untitled Note' : title,
      content: content,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    )).copyWith(
      title: title.isEmpty ? 'Untitled Note' : title,
      content: content,
      category: _category,
      tags: _tagsCtrl.text.trim(),
      colorHex: _colorHex,
      isPinned: _isPinned,
      isCode: _isCode,
      codeLanguage: _codeLanguage,
      hasReminder: _hasReminder,
      reminderTime: _hasReminder ? _reminderTime : null,
      reminderTitle: title.isNotEmpty ? title : 'Scheduled Reminder',
      reminderPriority: _reminderPriority,
      isReminderDismissed: false,
    );

    final saved = await ref.read(notesProvider.notifier).saveNote(note);

    if (mounted) {
      setState(() => _isSaving = false);
      if (saved != null) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.initialNote == null ? 'Note created!' : 'Note updated!'),
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to save note. Please try again.'),
            backgroundColor: Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  Future<void> _handleDelete() async {
    if (widget.initialNote == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Note?'),
        content: const Text('Are you sure you want to permanently delete this note?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      await ref.read(notesProvider.notifier).deleteNote(widget.initialNote!.id);
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Note deleted.'),
            backgroundColor: Color(0xFF64748B),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedColor = Color(int.parse('FF${_colorHex.replaceAll('#', '')}', radix: 16));

    return Dialog(
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 780),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Top Header Bar ──────────────────────────────────────────────
              Row(
                children: [
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: selectedColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    widget.initialNote == null ? 'New Note' : 'Edit Note',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: Icon(
                      _isPinned ? LucideIcons.pinOff : LucideIcons.pin,
                      size: 18,
                      color: _isPinned ? selectedColor : (isDark ? Colors.white54 : Colors.black45),
                    ),
                    tooltip: _isPinned ? 'Unpin note' : 'Pin to top',
                    onPressed: () => setState(() => _isPinned = !_isPinned),
                  ),
                  if (widget.initialNote != null)
                    IconButton(
                      icon: const Icon(LucideIcons.trash2, size: 18, color: Color(0xFFEF4444)),
                      tooltip: 'Delete Note',
                      onPressed: _handleDelete,
                    ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // ── Category & Code/Text Selector Strip ─────────────────────────
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ..._categories.map((cat) {
                      final isSel = _category == cat;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(cat),
                          selected: isSel,
                          onSelected: (val) {
                            if (val) {
                              setState(() {
                                _category = cat;
                                if (cat == 'Code') _isCode = true;
                                if (cat == 'Alarm') _hasReminder = true;
                              });
                            }
                          },
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                            color: isSel ? Colors.white : (isDark ? Colors.white70 : const Color(0xFF334155)),
                          ),
                          selectedColor: selectedColor,
                          backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          visualDensity: VisualDensity.compact,
                        ),
                      );
                    }),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.code2, size: 13, color: _isCode ? selectedColor : (isDark ? Colors.white60 : Colors.black54)),
                          const SizedBox(width: 4),
                          Text('Code Block', style: TextStyle(fontSize: 11.5, color: _isCode ? selectedColor : null)),
                        ],
                      ),
                      selected: _isCode,
                      onSelected: (v) => setState(() => _isCode = v),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      visualDensity: VisualDensity.compact,
                    ),
                    if (_isCode) ...[
                      const SizedBox(width: 6),
                      DropdownButton<String>(
                        value: _codeLanguage,
                        underline: const SizedBox.shrink(),
                        style: TextStyle(fontSize: 12, color: selectedColor, fontWeight: FontWeight.bold),
                        items: _languages.map((l) => DropdownMenuItem(value: l, child: Text(l.toUpperCase()))).toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _codeLanguage = v);
                        },
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // ── Title Input ─────────────────────────────────────────────────
              TextField(
                controller: _titleCtrl,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
                decoration: InputDecoration(
                  hintText: 'Note Title...',
                  hintStyle: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white30 : Colors.black26,
                  ),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const Divider(height: 16),

              // ── Content Editor Body ─────────────────────────────────────────
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: _isCode
                        ? (isDark ? const Color(0xFF0A0F1D) : const Color(0xFF1E293B))
                        : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  padding: const EdgeInsets.all(14),
                  child: TextField(
                    controller: _contentCtrl,
                    maxLines: null,
                    expands: true,
                    style: TextStyle(
                      fontFamily: _isCode ? 'monospace' : null,
                      fontSize: 13.5,
                      height: 1.5,
                      color: _isCode ? const Color(0xFF38BDF8) : (isDark ? Colors.white : const Color(0xFF1E293B)),
                    ),
                    decoration: InputDecoration(
                      hintText: _isCode
                          ? '// Paste or write your ${_codeLanguage.toUpperCase()} code here...\nclass Example {\n  // Code goes here\n}'
                          : 'Write your note, checklist, meeting points, rock task update, or thoughts here...',
                      hintStyle: TextStyle(
                        fontFamily: _isCode ? 'monospace' : null,
                        fontSize: 13,
                        color: _isCode ? Colors.white30 : (isDark ? Colors.white30 : Colors.black38),
                      ),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // ── Alarm / Reminder Setting Strip ──────────────────────────────
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: _hasReminder
                      ? const Color(0xFFF59E0B).withValues(alpha: 0.1)
                      : (isDark ? Colors.white.withValues(alpha: 0.03) : Colors.black.withValues(alpha: 0.02)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _hasReminder
                        ? const Color(0xFFF59E0B).withValues(alpha: 0.3)
                        : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.bellRing,
                      size: 18,
                      color: _hasReminder ? const Color(0xFFF59E0B) : (isDark ? Colors.white54 : Colors.black54),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _hasReminder && _reminderTime != null
                                ? 'Alarm Set: ${DateFormat('EEE, MMM d • hh:mm a').format(_reminderTime!)}'
                                : 'Set Alarm / Reminder Alert',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: _hasReminder ? const Color(0xFFD97706) : (isDark ? Colors.white70 : const Color(0xFF334155)),
                            ),
                          ),
                          if (_hasReminder && _reminderTime != null)
                            Text(
                              'Will trigger a pop-up alert and notification',
                              style: TextStyle(fontSize: 10.5, color: isDark ? Colors.white54 : Colors.black54),
                            ),
                        ],
                      ),
                    ),
                    if (_hasReminder)
                      OutlinedButton.icon(
                        onPressed: _pickReminderDateTime,
                        icon: const Icon(LucideIcons.calendarClock, size: 14),
                        label: const Text('Change', style: TextStyle(fontSize: 11)),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                      )
                    else
                      ElevatedButton.icon(
                        onPressed: _pickReminderDateTime,
                        icon: const Icon(LucideIcons.plus, size: 14),
                        label: const Text('Set Alarm', style: TextStyle(fontSize: 11)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFF59E0B),
                          foregroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                      ),
                    const SizedBox(width: 8),
                    Switch(
                      value: _hasReminder,
                      activeTrackColor: const Color(0xFFF59E0B),
                      activeThumbColor: Colors.white,
                      onChanged: (val) {
                        setState(() {
                          _hasReminder = val;
                          if (val && _reminderTime == null) {
                            _reminderTime = DateTime.now().add(const Duration(hours: 1));
                          }
                        });
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // ── Color Theme Strip & Action Buttons ───────────────────────────
              Row(
                children: [
                  // Palette
                  ..._colors.map((c) {
                    final colorVal = Color(int.parse('FF${c.replaceAll('#', '')}', radix: 16));
                    final isSel = _colorHex == c;
                    return InkWell(
                      onTap: () => setState(() => _colorHex = c),
                      borderRadius: BorderRadius.circular(100),
                      child: Container(
                        margin: const EdgeInsets.only(right: 8),
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: colorVal,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSel ? (isDark ? Colors.white : Colors.black) : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                    );
                  }),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text('Cancel', style: TextStyle(color: isDark ? Colors.white60 : Colors.black54)),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: _isSaving ? null : _handleSave,
                    icon: _isSaving
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(LucideIcons.check, size: 16),
                    label: Text(_isSaving ? 'Saving...' : 'Save Note'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: selectedColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
