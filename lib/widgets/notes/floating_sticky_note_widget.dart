import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/personal_note_model.dart';
import '../../providers/notes_provider.dart';

class FloatingStickyNoteWidget extends ConsumerStatefulWidget {
  final bool isAdmin;

  const FloatingStickyNoteWidget({super.key, this.isAdmin = false});

  @override
  ConsumerState<FloatingStickyNoteWidget> createState() => _FloatingStickyNoteWidgetState();
}

class _FloatingStickyNoteWidgetState extends ConsumerState<FloatingStickyNoteWidget>
    with SingleTickerProviderStateMixin {
  bool _isOpen = false;
  int _currentIndex = 0;
  Timer? _debounceTimer;
  bool _isSaving = false;

  late TextEditingController _titleCtrl;
  late TextEditingController _contentCtrl;
  String _selectedColor = '#FEF08A'; // Classic Post-it Yellow

  static const List<Map<String, String>> _stickyColors = [
    {'name': 'Yellow', 'hex': '#FEF08A', 'dark': '#EAB308'},
    {'name': 'Peach', 'hex': '#FED7AA', 'dark': '#F97316'},
    {'name': 'Mint', 'hex': '#BBF7D0', 'dark': '#22C55E'},
    {'name': 'Pink', 'hex': '#FBCFE8', 'dark': '#EC4899'},
    {'name': 'Lavender', 'hex': '#DDD6FE', 'dark': '#8B5CF6'},
    {'name': 'Sky', 'hex': '#BAE6FD', 'dark': '#0EA5E9'},
  ];

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController();
    _contentCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  void _loadNoteIntoControllers(PersonalNoteModel note) {
    if (_titleCtrl.text != note.title) {
      _titleCtrl.text = note.title;
    }
    if (_contentCtrl.text != note.content) {
      _contentCtrl.text = note.content;
    }
    _selectedColor = note.colorHex.isNotEmpty ? note.colorHex : '#FEF08A';
  }

  void _onContentChanged(List<PersonalNoteModel> stickyNotes) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 700), () {
      _saveCurrentSticky(stickyNotes);
    });
  }

  Future<void> _saveCurrentSticky(List<PersonalNoteModel> stickyNotes) async {
    if (stickyNotes.isEmpty) {
      // Create new note if none exists
      if (_titleCtrl.text.trim().isEmpty && _contentCtrl.text.trim().isEmpty) return;
      setState(() => _isSaving = true);
      await ref.read(notesProvider.notifier).createNote(
            title: _titleCtrl.text.trim().isEmpty ? 'Quick Note' : _titleCtrl.text.trim(),
            content: _contentCtrl.text,
            category: 'Sticky',
            colorHex: _selectedColor,
          );
      if (mounted) setState(() => _isSaving = false);
      return;
    }

    if (_currentIndex >= stickyNotes.length) {
      _currentIndex = 0;
    }
    final currentNote = stickyNotes[_currentIndex];
    setState(() => _isSaving = true);
    await ref.read(notesProvider.notifier).updateNote(
          currentNote,
          title: _titleCtrl.text.trim().isEmpty ? 'Quick Note' : _titleCtrl.text.trim(),
          content: _contentCtrl.text,
          category: 'Sticky',
          colorHex: _selectedColor,
        );
    if (mounted) setState(() => _isSaving = false);
  }

  Future<void> _createNewSticky() async {
    setState(() => _isSaving = true);
    final created = await ref.read(notesProvider.notifier).createNote(
          title: 'Sticky Note',
          content: '',
          category: 'Sticky',
          colorHex: _selectedColor,
        );
    if (mounted) {
      setState(() {
        _isSaving = false;
        _titleCtrl.text = 'Sticky Note';
        _contentCtrl.text = '';
      });
      // Switch index to new sticky note
      final updatedList = ref.read(notesProvider).notes.where((n) => n.isSticky).toList();
      final newIdx = updatedList.indexWhere((n) => n.id == created?.id);
      if (newIdx != -1) {
        setState(() => _currentIndex = newIdx);
      }
    }
  }

  Future<void> _deleteCurrentSticky(PersonalNoteModel note) async {
    await ref.read(notesProvider.notifier).deleteNote(note.id);
    if (mounted) {
      final remaining = ref.read(notesProvider).notes.where((n) => n.isSticky).length;
      setState(() {
        if (_currentIndex > 0) _currentIndex--;
        if (remaining <= 1) _isOpen = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final notesState = ref.watch(notesProvider);
    final stickyNotes = notesState.notes.where((n) => n.isSticky).toList();

    // If no sticky notes are created, do not show the floating widget on the screen
    if (stickyNotes.isEmpty) {
      return const SizedBox.shrink();
    }

    // Sync controllers with current note when open
    if (_isOpen && stickyNotes.isNotEmpty) {
      if (_currentIndex >= stickyNotes.length) {
        _currentIndex = stickyNotes.length - 1;
      }
      final cur = stickyNotes[_currentIndex];
      if (_titleCtrl.text.isEmpty && _contentCtrl.text.isEmpty) {
        _loadNoteIntoControllers(cur);
      }
    }

    final activeColorHex = _selectedColor;
    Color bgColor;
    try {
      final clean = activeColorHex.replaceAll('#', '');
      bgColor = Color(int.parse('FF$clean', radix: 16));
    } catch (_) {
      bgColor = const Color(0xFFFEF08A);
    }

    return Stack(
      alignment: Alignment.bottomRight,
      clipBehavior: Clip.none,
      children: [
        // ── 1. Floating Sticky Pad Window ──────────────────────────────────
        if (_isOpen)
          Container(
            width: 320,
            height: 380,
            margin: const EdgeInsets.only(bottom: 60, right: 8),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
              border: Border.all(
                color: Colors.black.withValues(alpha: 0.08),
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Tape Effect / Header Bar
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.04),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                    border: Border(
                      bottom: BorderSide(color: Colors.black.withValues(alpha: 0.06)),
                    ),
                  ),
                  child: Row(
                    children: [
                      // Tape visual indicator
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Row(
                          children: [
                            Icon(LucideIcons.stickyNote, size: 12, color: Color(0xFF854D0E)),
                            SizedBox(width: 4),
                            Text(
                              'STICKY',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8,
                                color: Color(0xFF854D0E),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Carousel Pager if multiple sticky notes
                      if (stickyNotes.length > 1) ...[
                        InkWell(
                          onTap: () {
                            if (_currentIndex > 0) {
                              setState(() {
                                _currentIndex--;
                                _loadNoteIntoControllers(stickyNotes[_currentIndex]);
                              });
                            }
                          },
                          child: Icon(
                            LucideIcons.chevronLeft,
                            size: 15,
                            color: _currentIndex > 0 ? Colors.black87 : Colors.black26,
                          ),
                        ),
                        Text(
                          '${_currentIndex + 1}/${stickyNotes.length}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                        InkWell(
                          onTap: () {
                            if (_currentIndex < stickyNotes.length - 1) {
                              setState(() {
                                _currentIndex++;
                                _loadNoteIntoControllers(stickyNotes[_currentIndex]);
                              });
                            }
                          },
                          child: Icon(
                            LucideIcons.chevronRight,
                            size: 15,
                            color: _currentIndex < stickyNotes.length - 1
                                ? Colors.black87
                                : Colors.black26,
                          ),
                        ),
                      ],

                      const Spacer(),

                      // New Sticky Button
                      Tooltip(
                        message: 'New Sticky Note',
                        child: InkWell(
                          onTap: _createNewSticky,
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.5),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(LucideIcons.plus, size: 14, color: Colors.black87),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),

                      // Pin Button
                      if (stickyNotes.isNotEmpty && _currentIndex < stickyNotes.length)
                        Tooltip(
                          message: stickyNotes[_currentIndex].isPinned ? 'Unpin' : 'Pin to top',
                          child: InkWell(
                            onTap: () async {
                              final cur = stickyNotes[_currentIndex];
                              await ref.read(notesProvider.notifier).togglePin(cur);
                            },
                            child: Icon(
                              stickyNotes[_currentIndex].isPinned
                                  ? LucideIcons.pinOff
                                  : LucideIcons.pin,
                              size: 14,
                              color: stickyNotes[_currentIndex].isPinned
                                  ? const Color(0xFFD97706)
                                  : Colors.black45,
                            ),
                          ),
                        ),
                      const SizedBox(width: 6),

                      // Delete Button
                      if (stickyNotes.isNotEmpty && _currentIndex < stickyNotes.length)
                        Tooltip(
                          message: 'Delete Sticky Note',
                          child: InkWell(
                            onTap: () => _deleteCurrentSticky(stickyNotes[_currentIndex]),
                            child: const Icon(LucideIcons.trash2, size: 14, color: Colors.black45),
                          ),
                        ),
                      const SizedBox(width: 6),

                      // Close / Minimize Button
                      Tooltip(
                        message: 'Minimize Sticky Pad',
                        child: InkWell(
                          onTap: () {
                            _saveCurrentSticky(stickyNotes);
                            setState(() => _isOpen = false);
                          },
                          child: const Icon(LucideIcons.x, size: 15, color: Colors.black87),
                        ),
                      ),
                    ],
                  ),
                ),

                // Color Palette Selector Row
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  color: Colors.black.withValues(alpha: 0.02),
                  child: Row(
                    children: [
                      const Text(
                        'Color: ',
                        style: TextStyle(fontSize: 10, color: Colors.black54, fontWeight: FontWeight.bold),
                      ),
                      ..._stickyColors.map((c) {
                        final hex = c['hex']!;
                        final isSelected = _selectedColor.toUpperCase() == hex.toUpperCase();
                        final col = Color(int.parse('FF${hex.replaceAll('#', '')}', radix: 16));
                        return GestureDetector(
                          onTap: () {
                            setState(() => _selectedColor = hex);
                            _saveCurrentSticky(stickyNotes);
                          },
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: col,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected ? Colors.black87 : Colors.black26,
                                width: isSelected ? 2.0 : 0.8,
                              ),
                            ),
                          ),
                        );
                      }),
                      const Spacer(),
                      if (_isSaving)
                        const Row(
                          children: [
                            SizedBox(
                              width: 10,
                              height: 10,
                              child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.black54),
                            ),
                            SizedBox(width: 4),
                            Text('Saving...', style: TextStyle(fontSize: 10, color: Colors.black54)),
                          ],
                        )
                      else
                        const Row(
                          children: [
                            Icon(LucideIcons.check, size: 10, color: Colors.black45),
                            SizedBox(width: 2),
                            Text('Saved', style: TextStyle(fontSize: 10, color: Colors.black45)),
                          ],
                        ),
                    ],
                  ),
                ),

                // Editable Title
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 2),
                  child: TextField(
                    controller: _titleCtrl,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                    decoration: const InputDecoration(
                      hintText: 'Note Title...',
                      hintStyle: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.black38,
                      ),
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                    ),
                    onChanged: (_) => _onContentChanged(stickyNotes),
                  ),
                ),

                // Editable Content Area
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                    child: TextField(
                      controller: _contentCtrl,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF1E293B),
                        height: 1.45,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Jot down quick thoughts, tasks, paste links or snippets here...',
                        hintStyle: TextStyle(fontSize: 12.5, color: Colors.black38),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                      onChanged: (_) => _onContentChanged(stickyNotes),
                    ),
                  ),
                ),

                // Bottom Footer: Link to full notebook
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.04),
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: () {
                          setState(() => _isOpen = false);
                          final targetRoute = widget.isAdmin ? '/admin/notes' : '/employee/notes';
                          ref.read(notesProvider.notifier).setCategory('Sticky Notes');
                          context.go(targetRoute);
                        },
                        child: const Row(
                          children: [
                            Icon(LucideIcons.externalLink, size: 11, color: Colors.black54),
                            SizedBox(width: 4),
                            Text(
                              'Open Notebook',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: () => _saveCurrentSticky(stickyNotes),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Save Note',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

        // ── 2. Floating Action Button / Pill ──────────────────────────────
        InkWell(
          onTap: () {
            if (!_isOpen) {
              // Load active sticky note
              if (stickyNotes.isNotEmpty) {
                if (_currentIndex >= stickyNotes.length) _currentIndex = 0;
                _loadNoteIntoControllers(stickyNotes[_currentIndex]);
              } else {
                _createNewSticky();
              }
            } else {
              _saveCurrentSticky(stickyNotes);
            }
            setState(() => _isOpen = !_isOpen);
          },
          borderRadius: BorderRadius.circular(28),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFEF08A), Color(0xFFFDE047)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(28),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFCA8A04).withValues(alpha: 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
              border: Border.all(
                color: const Color(0xFFEAB308),
                width: 1.2,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  LucideIcons.stickyNote,
                  size: 18,
                  color: Color(0xFF713F12),
                ),
                const SizedBox(width: 8),
                Text(
                  _isOpen ? 'Close Sticky' : 'Sticky Note',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF713F12),
                  ),
                ),
                if (stickyNotes.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF713F12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${stickyNotes.length}',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFFEF08A),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
