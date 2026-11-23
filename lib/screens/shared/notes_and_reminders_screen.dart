import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/personal_note_model.dart';
import '../../providers/notes_provider.dart';
import '../../widgets/notes/note_editor_dialog.dart';
import '../../widgets/notes/alarm_alert_dialog.dart';

class NotesAndRemindersScreen extends ConsumerStatefulWidget {
  final bool isAdmin;

  const NotesAndRemindersScreen({super.key, this.isAdmin = false});

  @override
  ConsumerState<NotesAndRemindersScreen> createState() => _NotesAndRemindersScreenState();
}

class _NotesAndRemindersScreenState extends ConsumerState<NotesAndRemindersScreen> {
  final _searchCtrl = TextEditingController();

  final List<Map<String, dynamic>> _filterCategories = [
    {'label': 'All', 'icon': LucideIcons.layers},
    {'label': 'Pinned', 'icon': LucideIcons.pin},
    {'label': 'Sticky Notes', 'icon': LucideIcons.stickyNote},
    {'label': 'Code', 'icon': LucideIcons.code2},
    {'label': 'Rock Task', 'icon': LucideIcons.listTodo},
    {'label': 'Alarms', 'icon': LucideIcons.bellRing},
    {'label': 'General', 'icon': LucideIcons.fileText},
    {'label': 'Personal', 'icon': LucideIcons.user},
    {'label': 'Meeting', 'icon': LucideIcons.calendar},
  ];

  @override
  void initState() {
    super.initState();
    // Listen to live alarm stream so dialog pops up on this screen if an alarm fires
    ref.read(notesProvider.notifier).dueAlarmStream.listen((dueNote) {
      if (mounted) {
        AlarmAlertDialog.show(context, dueNote);
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final notesState = ref.watch(notesProvider);
    final notes = notesState.filteredNotes;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Column(
          children: [
            // ── 1. Top Header Bar ───────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                border: Border(
                  bottom: BorderSide(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          LucideIcons.notebookPen,
                          color: Color(0xFF6366F1),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Personal Notes & Alarms',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                              ),
                            ),
                            Text(
                              'Your private mobile-style notebook for code snippets, rock tasks, thoughts & timed reminders.',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white54 : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => NoteEditorDialog.show(context, category: 'Sticky'),
                        icon: const Icon(LucideIcons.stickyNote, size: 15, color: Color(0xFFD97706)),
                        label: const Text('Add Sticky', style: TextStyle(color: Color(0xFFD97706), fontWeight: FontWeight.bold)),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: const Color(0xFFFEF08A).withValues(alpha: 0.35),
                          side: const BorderSide(color: Color(0xFFFBBF24)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: () => NoteEditorDialog.show(context, isAlarm: true),
                        icon: const Icon(LucideIcons.bellRing, size: 15, color: Color(0xFFF59E0B)),
                        label: const Text('Set Alarm', style: TextStyle(color: Color(0xFFF59E0B))),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFF59E0B)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        onPressed: () => NoteEditorDialog.show(context),
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: const Text('New Note'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6366F1),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Search & Filter Row
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 40,
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: (val) => ref.read(notesProvider.notifier).setSearchQuery(val),
                            decoration: InputDecoration(
                              hintText: 'Search notes, code snippets, rock tasks...',
                              hintStyle: TextStyle(
                                fontSize: 13,
                                color: isDark ? Colors.white38 : Colors.grey.shade400,
                              ),
                              prefixIcon: const Icon(LucideIcons.search, size: 16),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(LucideIcons.x, size: 14),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        ref.read(notesProvider.notifier).setSearchQuery('');
                                      },
                                    )
                                  : null,
                              filled: true,
                              fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Category Pills
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _filterCategories.map((cat) {
                        final label = cat['label'] as String;
                        final icon = cat['icon'] as IconData;
                        final isSel = notesState.selectedCategory == label;

                        int? count;
                        if (label == 'All') count = notesState.notes.length;
                        if (label == 'Sticky Notes') count = notesState.stickyCount;
                        if (label == 'Code') count = notesState.codeCount;
                        if (label == 'Rock Task') count = notesState.rockCount;
                        if (label == 'Alarms') count = notesState.activeAlarmsCount;

                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: InkWell(
                            onTap: () => ref.read(notesProvider.notifier).setCategory(label),
                            borderRadius: BorderRadius.circular(20),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: isSel
                                    ? const Color(0xFF6366F1)
                                    : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isSel
                                      ? const Color(0xFF6366F1)
                                      : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    icon,
                                    size: 13,
                                    color: isSel ? Colors.white : (isDark ? Colors.white70 : const Color(0xFF475569)),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    label,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                                      color: isSel ? Colors.white : (isDark ? Colors.white70 : const Color(0xFF475569)),
                                    ),
                                  ),
                                  if (count != null && count > 0) ...[
                                    const SizedBox(width: 5),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: isSel
                                            ? Colors.white.withValues(alpha: 0.25)
                                            : (isDark ? Colors.white12 : Colors.black12),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '$count',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: isSel ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),

            // ── 2. Notes Grid / List View ───────────────────────────────────
            Expanded(
              child: notesState.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : notes.isEmpty
                      ? _buildEmptyState(isDark)
                      : Padding(
                          padding: const EdgeInsets.all(20),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final crossAxisCount = constraints.maxWidth > 1200
                                  ? 4
                                  : (constraints.maxWidth > 800 ? 3 : (constraints.maxWidth > 500 ? 2 : 1));

                              return GridView.builder(
                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: crossAxisCount,
                                  crossAxisSpacing: 16,
                                  mainAxisSpacing: 16,
                                  mainAxisExtent: 250,
                                ),
                                itemCount: notes.length,
                                itemBuilder: (ctx, index) {
                                  final note = notes[index];
                                  return _buildNoteCard(note, isDark);
                                },
                              );
                            },
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(PersonalNoteModel note) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Note'),
        content: Text('Are you sure you want to delete "${note.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(notesProvider.notifier).deleteNote(note.id);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF6366F1).withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              LucideIcons.notebookPen,
              size: 48,
              color: Color(0xFF6366F1),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No notes found in this view',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Write code snippets, capture rock tasks, or set an alarm reminder.',
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: () => NoteEditorDialog.show(context),
            icon: const Icon(LucideIcons.plus, size: 16),
            label: const Text('Create New Note'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoteCard(PersonalNoteModel note, bool isDark) {
    if (note.isSticky) {
      return _buildStickyNoteCard(note, isDark);
    }
    final noteColor = note.color;
    final isAlarmActive = note.hasReminder && !note.isReminderDismissed;

    return InkWell(
      onTap: () => NoteEditorDialog.show(context, note: note),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: note.isPinned
                ? noteColor.withValues(alpha: 0.6)
                : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
            width: note.isPinned ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Accent Color Strip & Badges
            Container(
              height: 4,
              decoration: BoxDecoration(
                color: noteColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: noteColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          note.isCode
                              ? LucideIcons.code2
                              : (note.category == 'Rock Task'
                                  ? LucideIcons.listTodo
                                  : (note.hasReminder ? LucideIcons.bell : LucideIcons.fileText)),
                          size: 11,
                          color: noteColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          note.isCode ? note.codeLanguage.toUpperCase() : note.category,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: noteColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (note.isSticky) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF08A),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFEAB308), width: 0.8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.stickyNote, size: 10, color: Color(0xFF854D0E)),
                          SizedBox(width: 3),
                          Text('STICKY', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(0xFF854D0E))),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Tooltip(
                    message: note.isSticky ? 'Unpin from Screen Sticky' : 'Pin to Screen as Sticky Note',
                    child: InkWell(
                      onTap: () => ref.read(notesProvider.notifier).toggleSticky(note),
                      child: Icon(
                        LucideIcons.stickyNote,
                        size: 15,
                        color: note.isSticky
                            ? const Color(0xFFD97706)
                            : (isDark ? Colors.white38 : Colors.black26),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (note.isPinned)
                    Icon(LucideIcons.pin, size: 14, color: noteColor),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () => ref.read(notesProvider.notifier).togglePin(note),
                    child: Icon(
                      note.isPinned ? LucideIcons.pinOff : LucideIcons.pin,
                      size: 14,
                      color: isDark ? Colors.white38 : Colors.black26,
                    ),
                  ),
                ],
              ),
            ),

            // Note Title
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(
                note.title,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: 6),

            // Content Body Preview
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: note.isCode
                    ? Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0A0F1D) : const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          note.content,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            color: Color(0xFF38BDF8),
                            height: 1.35,
                          ),
                          maxLines: 5,
                          overflow: TextOverflow.ellipsis,
                        ),
                      )
                    : Text(
                        note.content,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: isDark ? Colors.white70 : const Color(0xFF475569),
                        ),
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                      ),
              ),
            ),

            const Divider(height: 12),

            // Bottom Info: Alarm & Date
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Row(
                children: [
                  if (isAlarmActive && note.reminderTime != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.bellRing, size: 10, color: Color(0xFFF59E0B)),
                          const SizedBox(width: 4),
                          Text(
                            DateFormat('hh:mm a').format(note.reminderTime!),
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFD97706),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      DateFormat('MMM d').format(note.updatedAt),
                      style: TextStyle(
                        fontSize: 10.5,
                        color: isDark ? Colors.white38 : Colors.grey.shade500,
                      ),
                    ),
                  ),
                  if (note.isCode)
                    IconButton(
                      icon: const Icon(LucideIcons.copy, size: 14),
                      tooltip: 'Copy Code',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: note.content));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Code copied to clipboard!'),
                            backgroundColor: Color(0xFF10B981),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStickyNoteCard(PersonalNoteModel note, bool isDark) {
    Color bgColor;
    try {
      final clean = note.colorHex.replaceAll('#', '');
      bgColor = Color(int.parse('FF$clean', radix: 16));
    } catch (_) {
      bgColor = const Color(0xFFFEF08A);
    }

    return InkWell(
      onTap: () => NoteEditorDialog.show(context, note: note),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
          border: Border.all(
            color: note.isPinned ? const Color(0xFFD97706) : Colors.black.withValues(alpha: 0.08),
            width: note.isPinned ? 1.8 : 1.0,
          ),
        ),
        child: Stack(
          children: [
            // Top Scotch Tape Effect
            Align(
              alignment: Alignment.topCenter,
              child: Container(
                width: 48,
                height: 12,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 2,
                    ),
                  ],
                ),
              ),
            ),

            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Action Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 10, 4),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.stickyNote, size: 10, color: Color(0xFF713F12)),
                            SizedBox(width: 3),
                            Text(
                              'STICKY',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                                color: Color(0xFF713F12),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: () => ref.read(notesProvider.notifier).togglePin(note),
                        child: Icon(
                          note.isPinned ? LucideIcons.pinOff : LucideIcons.pin,
                          size: 14,
                          color: note.isPinned ? const Color(0xFFD97706) : Colors.black38,
                        ),
                      ),
                    ],
                  ),
                ),

                // Title
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Text(
                    note.title,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 6),

                // Content
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Text(
                      note.content,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.45,
                        color: Color(0xFF334155),
                      ),
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),

                // Bottom Date & Actions
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 6, 10, 8),
                  child: Row(
                    children: [
                      Text(
                        DateFormat('MMM d, h:mm a').format(note.updatedAt),
                        style: const TextStyle(
                          fontSize: 10,
                          color: Colors.black45,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(LucideIcons.copy, size: 13, color: Colors.black54),
                        tooltip: 'Copy Note',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: '${note.title}\n\n${note.content}'));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Sticky note copied to clipboard!'),
                              backgroundColor: Color(0xFF10B981),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(LucideIcons.trash2, size: 13, color: Colors.black54),
                        tooltip: 'Delete Note',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => _confirmDelete(note),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
