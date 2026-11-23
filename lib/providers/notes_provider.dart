import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/personal_note_model.dart';
import '../services/note_service.dart';
import 'notification_provider.dart';

final noteServiceProvider = Provider<NoteService>((ref) => NoteService());

class NotesState {
  final List<PersonalNoteModel> notes;
  final bool isLoading;
  final String selectedCategory; // 'All', 'Pinned', 'Code', 'Rock Task', 'Alarms', 'Personal', 'Meeting'
  final String searchQuery;
  final Set<int> firedAlarmIds; // Track alarms fired in this session so they don't spam popups

  NotesState({
    this.notes = const [],
    this.isLoading = false,
    this.selectedCategory = 'All',
    this.searchQuery = '',
    Set<int>? firedAlarmIds,
  }) : firedAlarmIds = firedAlarmIds ?? {};

  List<PersonalNoteModel> get filteredNotes {
    return notes.where((note) {
      // Category filter
      if (selectedCategory == 'Pinned') {
        if (!note.isPinned) return false;
      } else if (selectedCategory == 'Sticky Notes' || selectedCategory == 'Sticky') {
        if (!note.isSticky) return false;
      } else if (selectedCategory == 'Code') {
        if (!note.isCode && note.category != 'Code') return false;
      } else if (selectedCategory == 'Rock Task') {
        if (note.category != 'Rock Task') return false;
      } else if (selectedCategory == 'Alarms') {
        if (!note.hasReminder) return false;
      } else if (selectedCategory != 'All') {
        if (note.category.toLowerCase() != selectedCategory.toLowerCase()) return false;
      }

      // Search filter
      if (searchQuery.isNotEmpty) {
        final query = searchQuery.toLowerCase();
        final matchTitle = note.title.toLowerCase().contains(query);
        final matchContent = note.content.toLowerCase().contains(query);
        final matchTags = note.tags.toLowerCase().contains(query);
        if (!matchTitle && !matchContent && !matchTags) return false;
      }

      return true;
    }).toList();
  }

  int get codeCount => notes.where((n) => n.isCode || n.category == 'Code').length;
  int get rockCount => notes.where((n) => n.category == 'Rock Task').length;
  int get activeAlarmsCount => notes.where((n) => n.hasReminder && !n.isReminderDismissed).length;
  int get stickyCount => notes.where((n) => n.isSticky).length;
  List<PersonalNoteModel> get stickyNotes => notes.where((n) => n.isSticky).toList();

  NotesState copyWith({
    List<PersonalNoteModel>? notes,
    bool? isLoading,
    String? selectedCategory,
    String? searchQuery,
    Set<int>? firedAlarmIds,
  }) {
    return NotesState(
      notes: notes ?? this.notes,
      isLoading: isLoading ?? this.isLoading,
      selectedCategory: selectedCategory ?? this.selectedCategory,
      searchQuery: searchQuery ?? this.searchQuery,
      firedAlarmIds: firedAlarmIds ?? this.firedAlarmIds,
    );
  }
}

class NotesNotifier extends StateNotifier<NotesState> {
  final NoteService _service;
  final Ref _ref;
  Timer? _alarmTimer;

  // Stream controller to broadcast due alarms for UI popups
  final _dueAlarmController = StreamController<PersonalNoteModel>.broadcast();
  Stream<PersonalNoteModel> get dueAlarmStream => _dueAlarmController.stream;

  NotesNotifier(this._service, this._ref) : super(NotesState()) {
    loadNotes();
    _startAlarmWatcher();
  }

  @override
  void dispose() {
    _alarmTimer?.cancel();
    _dueAlarmController.close();
    super.dispose();
  }

  void _startAlarmWatcher() {
    _alarmTimer?.cancel();
    // Check every 10 seconds for alarms that are due
    _alarmTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _checkDueAlarms();
    });
  }

  void _checkDueAlarms() {
    final now = DateTime.now();
    for (final note in state.notes) {
      if (note.hasReminder &&
          !note.isReminderDismissed &&
          note.reminderTime != null &&
          !state.firedAlarmIds.contains(note.id)) {
        if (now.isAfter(note.reminderTime!) || now.isAtSameMomentAs(note.reminderTime!)) {
          // Alarm is due!
          final updatedFired = Set<int>.from(state.firedAlarmIds)..add(note.id);
          state = state.copyWith(firedAlarmIds: updatedFired);

          // Push to dueAlarmStream for dialog pop up
          _dueAlarmController.add(note);

          // Also push to notification bell
          try {
            _ref.read(notificationProvider.notifier).addNotification(
                  AppNotification(
                    title: '⏰ Alarm: ${note.reminderTitle ?? note.title}',
                    message: note.content.isNotEmpty
                        ? (note.content.length > 80 ? '${note.content.substring(0, 80)}...' : note.content)
                        : 'Reminder scheduled for now.',
                    time: 'Just now',
                    icon: LucideIcons.bellRing,
                    category: 'Reminder',
                  ),
                );
          } catch (_) {}
        }
      }
    }
  }

  Future<void> loadNotes() async {
    state = state.copyWith(isLoading: true);
    try {
      final list = await _service.getNotes();
      state = state.copyWith(notes: list, isLoading: false);
      _checkDueAlarms();
    } catch (e) {
      debugPrint("Error loading notes: $e");
      state = state.copyWith(isLoading: false);
    }
  }

  void setCategory(String category) {
    state = state.copyWith(selectedCategory: category);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  Future<PersonalNoteModel?> saveNote(PersonalNoteModel note) async {
    state = state.copyWith(isLoading: true);
    PersonalNoteModel? saved;
    try {
      if (note.id == 0) {
        saved = await _service.createNote(note);
        if (saved != null) {
          state = state.copyWith(
            notes: [saved, ...state.notes],
            isLoading: false,
          );
        }
      } else {
        saved = await _service.updateNote(note);
        if (saved != null) {
          final updated = state.notes.map((n) => n.id == saved!.id ? saved : n).toList();
          state = state.copyWith(notes: updated, isLoading: false);
        }
      }
      return saved;
    } catch (e) {
      debugPrint("Error saving note: $e");
      state = state.copyWith(isLoading: false);
      return null;
    }
  }

  Future<PersonalNoteModel?> createNote({
    required String title,
    required String content,
    String category = 'General',
    String colorHex = '#6366F1',
    bool isPinned = false,
    bool isCode = false,
    String codeLanguage = 'dart',
    bool hasReminder = false,
    DateTime? reminderTime,
    String? reminderTitle,
    String reminderPriority = 'Normal',
  }) async {
    final newNote = PersonalNoteModel(
      id: 0,
      userId: 0,
      title: title,
      content: content,
      category: category,
      colorHex: colorHex,
      isPinned: isPinned,
      isCode: isCode,
      codeLanguage: codeLanguage,
      hasReminder: hasReminder,
      reminderTime: reminderTime,
      reminderTitle: reminderTitle,
      reminderPriority: reminderPriority,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    return saveNote(newNote);
  }

  Future<PersonalNoteModel?> updateNote(
    PersonalNoteModel note, {
    String? title,
    String? content,
    String? category,
    String? colorHex,
    bool? isPinned,
  }) async {
    final updated = note.copyWith(
      title: title,
      content: content,
      category: category,
      colorHex: colorHex,
      isPinned: isPinned,
      updatedAt: DateTime.now(),
    );
    return saveNote(updated);
  }

  Future<bool> deleteNote(int noteId) async {
    try {
      final ok = await _service.deleteNote(noteId);
      if (ok) {
        final updated = state.notes.where((n) => n.id != noteId).toList();
        state = state.copyWith(notes: updated);
        return true;
      }
      return false;
    } catch (e) {
      debugPrint("Error deleting note: $e");
      return false;
    }
  }

  Future<void> togglePin(PersonalNoteModel note) async {
    final updated = note.copyWith(isPinned: !note.isPinned);
    await saveNote(updated);
  }

  Future<void> toggleSticky(PersonalNoteModel note) async {
    final newCategory = note.isSticky ? 'General' : 'Sticky';
    final updated = note.copyWith(
      category: newCategory,
      colorHex: newCategory == 'Sticky' && (note.colorHex == '#6366F1' || note.colorHex.isEmpty)
          ? '#FEF08A'
          : note.colorHex,
    );
    await saveNote(updated);
  }

  Future<void> dismissAlarm(int noteId) async {
    try {
      final updated = await _service.dismissReminder(noteId);
      if (updated != null) {
        final list = state.notes.map((n) => n.id == noteId ? updated : n).toList();
        final fired = Set<int>.from(state.firedAlarmIds)..add(noteId);
        state = state.copyWith(notes: list, firedAlarmIds: fired);
      }
    } catch (e) {
      debugPrint("Error dismissing alarm: $e");
    }
  }

  Future<void> snoozeAlarm(int noteId, {int minutes = 5}) async {
    try {
      final updated = await _service.snoozeReminder(noteId, minutes: minutes);
      if (updated != null) {
        final list = state.notes.map((n) => n.id == noteId ? updated : n).toList();
        final fired = Set<int>.from(state.firedAlarmIds)..remove(noteId);
        state = state.copyWith(notes: list, firedAlarmIds: fired);
      }
    } catch (e) {
      debugPrint("Error snoozing alarm: $e");
    }
  }
}

final notesProvider = StateNotifierProvider<NotesNotifier, NotesState>((ref) {
  final service = ref.watch(noteServiceProvider);
  return NotesNotifier(service, ref);
});
