import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:intl/intl.dart';
import '../models/today_task_model.dart';
import '../repositories/task_repository.dart';
import 'activity_log_provider.dart';
import 'auth_provider.dart';
import 'projects_provider.dart';

// ═══════════════════════════════════════════════════════════════════════════════
//  Main Provider & Status Providers
// ═══════════════════════════════════════════════════════════════════════════════

final todayTasksProvider =
    StateNotifierProvider<TodayTasksNotifier, List<TodayTask>>((ref) {
  return TodayTasksNotifier(ref);
});

final todayTasksLoadingProvider = StateProvider<bool>((ref) => false);
final todayTasksErrorProvider = StateProvider<String?>((ref) => null);
final todayTasksSelectedDateProvider = StateProvider<DateTime>((ref) => DateTime.now());
final todayTasksLastDeletedProvider = StateProvider<TodayTask?>((ref) => null);

// ═══════════════════════════════════════════════════════════════════════════════
//  Derived Stats Provider
// ═══════════════════════════════════════════════════════════════════════════════

class TaskStats {
  final int totalCount;
  final int personalPending;
  final int assignedPending;
  final int completedCount;
  final int inProgressCount;
  final int overdueCount;

  const TaskStats({
    this.totalCount = 0,
    this.personalPending = 0,
    this.assignedPending = 0,
    this.completedCount = 0,
    this.inProgressCount = 0,
    this.overdueCount = 0,
  });
}

final taskStatsProvider = Provider<TaskStats>((ref) {
  final tasks = ref.watch(todayTasksProvider);
  return TaskStats(
    totalCount: tasks.length,
    personalPending: tasks.where((t) => t.isPersonal && !t.isCompleted).length,
    assignedPending: tasks.where((t) => t.isEmployee && !t.isCompleted).length,
    completedCount: tasks.where((t) => t.isCompleted).length,
    inProgressCount: tasks.where((t) => t.isInProgress).length,
    overdueCount: tasks.where((t) => t.isOverdue).length,
  );
});

// ═══════════════════════════════════════════════════════════════════════════════
//  Notifier — Unified Single Source of Truth with Date Cache & Optimistic Rollback
// ═══════════════════════════════════════════════════════════════════════════════

class TodayTasksNotifier extends StateNotifier<List<TodayTask>> {
  TodayTasksNotifier(this.ref) : super([]) {
    Future.microtask(() => _loadForDate(_selectedDate));
  }

  final Ref ref;
  final _repo = TaskRepository.instance;

  DateTime _selectedDate = DateTime.now();
  DateTime get selectedDate => _selectedDate;

  // In-memory date cache keyed by 'YYYY-MM-DD'
  final Map<String, List<TodayTask>> _dateCache = {};
  Map<String, List<TodayTask>> get dateCache => Map.unmodifiable(_dateCache);

  TodayTask? _lastDeletedTask;
  TodayTask? get lastDeletedTask => _lastDeletedTask;

  String _formatDateKey(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  /// Change active date view with cache-first instant rendering
  Future<void> changeDate(DateTime newDate, {bool forceRefresh = false}) async {
    _selectedDate = newDate;
    ref.read(todayTasksSelectedDateProvider.notifier).state = newDate;
    final dateKey = _formatDateKey(newDate);

    if (!forceRefresh && _dateCache.containsKey(dateKey)) {
      state = List<TodayTask>.from(_dateCache[dateKey]!);
      // Background revalidation
      _loadForDate(newDate, silent: true);
      return;
    }

    await _loadForDate(newDate);
  }

  /// Reload current selected date from backend
  Future<void> refresh() async => _loadForDate(_selectedDate, forceRefresh: true);

  Future<void> _loadForDate(
    DateTime date, {
    bool silent = false,
    bool forceRefresh = false,
  }) async {
    if (!silent) {
      ref.read(todayTasksLoadingProvider.notifier).state = true;
      ref.read(todayTasksErrorProvider.notifier).state = null;
    }

    try {
      final tasks = await _repo.getAllTasks(date: date);
      _sortTasks(tasks);
      _dateCache[_formatDateKey(date)] = tasks;
      state = tasks;
      if (!silent) {
        ref.read(todayTasksErrorProvider.notifier).state = null;
      }
    } catch (e) {
      if (!silent) {
        ref.read(todayTasksErrorProvider.notifier).state = e.toString();
      }
    } finally {
      if (!silent) {
        ref.read(todayTasksLoadingProvider.notifier).state = false;
      }
    }
  }

  // ── Sort ─────────────────────────────────────────────────────────────────────
  // Simple office order:
  // INCOMPLETE:
  // 1. Earlier due date first, when due date exists
  // 2. Tasks without due date after dated tasks
  // 3. Creation date / ID descending as deterministic fallback
  // COMPLETED:
  // 1. Most recently completed first (sink to bottom)
  void _sortTasks(List<TodayTask> tasks) {
    tasks.sort((a, b) {
      // Completed always sink to bottom
      if (a.isCompleted && !b.isCompleted) return 1;
      if (!a.isCompleted && b.isCompleted) return -1;

      // Both completed: sort by completedAt or updatedAt descending
      if (a.isCompleted && b.isCompleted) {
        final aTime = a.completedAt ?? a.updatedAt;
        final bTime = b.completedAt ?? b.updatedAt;
        final timeComp = bTime.compareTo(aTime);
        if (timeComp != 0) return timeComp;
        return b.id.compareTo(a.id);
      }

      // Incomplete tasks:
      // 1. Earlier due date first, when due date exists
      // 2. Tasks without due date after dated tasks
      if (a.dueDate != null && b.dueDate != null) {
        final dueComp = a.dueDate!.compareTo(b.dueDate!);
        if (dueComp != 0) return dueComp;
      } else if (a.dueDate != null) {
        return -1;
      } else if (b.dueDate != null) {
        return 1;
      }

      // 3. Creation date / ID descending as deterministic fallback
      final createdComp = b.createdAt.compareTo(a.createdAt);
      if (createdComp != 0) return createdComp;
      return b.id.compareTo(a.id);
    });
  }

  // ── Add Task ─────────────────────────────────────────────────────────────────
  Future<TodayTask?> addTask(TodayTask task) async {
    try {
      ref.read(todayTasksErrorProvider.notifier).state = null;
      final persisted = await _repo.insertTask(task);
      final list = [...state, persisted];
      _sortTasks(list);
      _dateCache[_formatDateKey(_selectedDate)] = list;
      state = list;
      _log('Added task: "${persisted.title}"');
      _refreshProjectsIfLinked(persisted.projectId);
      try {
        ref.read(allWorkspaceTasksProvider.notifier).refresh();
      } catch (_) {}
      return persisted;
    } catch (e) {
      ref.read(todayTasksErrorProvider.notifier).state = e.toString();
      return null;
    }
  }

  // ── Update Task with Optimistic Rollback ──────────────────────────────────────
  Future<bool> updateTask(TodayTask updatedTask) async {
    final previousList = state;
    final previousCache = Map<String, List<TodayTask>>.from(_dateCache);

    final list = state
        .map((t) => t.id == updatedTask.id ? updatedTask : t)
        .toList();
    _sortTasks(list);
    _dateCache[_formatDateKey(_selectedDate)] = list;
    state = list; // Instant optimistic update

    try {
      final persisted = await _repo.updateTask(updatedTask);
      final reconciled = state
          .map((t) => t.id == persisted.id ? persisted : t)
          .toList();
      _sortTasks(reconciled);
      _dateCache[_formatDateKey(_selectedDate)] = reconciled;
      state = reconciled;
      _log('Updated task: "${persisted.title}"');
      _refreshProjectsIfLinked(persisted.projectId);
      try {
        ref.read(allWorkspaceTasksProvider.notifier).refresh();
      } catch (_) {}
      return true;
    } catch (e) {
      // Rollback on server failure
      state = previousList;
      _dateCache.clear();
      _dateCache.addAll(previousCache);
      ref.read(todayTasksErrorProvider.notifier).state = e.toString();
      return false;
    }
  }

  // ── Status Mutations with Optimistic Updates & Rollback ──────────────────────
  Future<bool> toggleTaskStatus(dynamic id) async {
    final intId = id is int ? id : (int.tryParse(id.toString()) ?? 0);
    final taskIndex = state.indexWhere((t) => t.id == intId);
    if (taskIndex == -1) return false;

    final task = state[taskIndex];
    final nextStatus = task.isCompleted ? 'Pending' : 'Completed';
    return await _applyStatus(task, nextStatus);
  }

  Future<bool> setStatus(dynamic id, String newStatus) async {
    final intId = id is int ? id : (int.tryParse(id.toString()) ?? 0);
    final taskIndex = state.indexWhere((t) => t.id == intId);
    if (taskIndex == -1) return false;

    final task = state[taskIndex];
    return await _applyStatus(task, newStatus);
  }

  Future<bool> _applyStatus(TodayTask task, String newStatus) async {
    final previousList = state;
    final previousCache = Map<String, List<TodayTask>>.from(_dateCache);

    final isDone = newStatus.toLowerCase() == 'completed' || newStatus.toLowerCase() == 'done';
    final updated = task.copyWith(
      status: newStatus,
      updatedAt: DateTime.now(),
      completedAt: isDone ? DateTime.now() : null,
      clearCompletedAt: !isDone,
    );

    final list = state.map((t) => t.id == task.id ? updated : t).toList();
    _sortTasks(list);
    _dateCache[_formatDateKey(_selectedDate)] = list;
    state = list; // Optimistic update

    try {
      final persisted = await _repo.updateStatus(task.id, newStatus);
      final reconciled = state
          .map((t) => t.id == persisted.id ? persisted : t)
          .toList();
      _sortTasks(reconciled);
      _dateCache[_formatDateKey(_selectedDate)] = reconciled;
      state = reconciled;
      if (isDone) {
        _log('Completed task: "${task.title}"');
      }
      _refreshProjectsIfLinked(task.projectId);
      return true;
    } catch (e) {
      // Rollback on server failure
      state = previousList;
      _dateCache.clear();
      _dateCache.addAll(previousCache);
      ref.read(todayTasksErrorProvider.notifier).state = e.toString();
      return false;
    }
  }

  // ── Delete with Rollback & Undo Support ──────────────────────────────────────
  Future<bool> deleteTask(dynamic id) async {
    final intId = id is int ? id : (int.tryParse(id.toString()) ?? 0);
    final taskIndex = state.indexWhere((t) => t.id == intId);
    if (taskIndex == -1) return false;

    final task = state[taskIndex];
    final previousList = state;
    final previousCache = Map<String, List<TodayTask>>.from(_dateCache);

    _lastDeletedTask = task;
    ref.read(todayTasksLastDeletedProvider.notifier).state = task;

    final list = state.where((t) => t.id != intId).toList();
    _dateCache[_formatDateKey(_selectedDate)] = list;
    state = list; // Optimistic immediate removal

    try {
      await _repo.deleteTask(intId);
      _log('Deleted task: "${task.title}"');
      _refreshProjectsIfLinked(task.projectId);
      try {
        ref.read(allWorkspaceTasksProvider.notifier).refresh();
      } catch (_) {}
      return true;
    } catch (e) {
      // Rollback on failure (e.g. 403 Forbidden on Admin tasks)
      state = previousList;
      _dateCache.clear();
      _dateCache.addAll(previousCache);
      ref.read(todayTasksErrorProvider.notifier).state = e.toString();
      return false;
    }
  }

  // ── Restore / Undo ───────────────────────────────────────────────────────────
  Future<bool> restoreTask(dynamic id) async {
    final intId = id is int ? id : (int.tryParse(id.toString()) ?? 0);
    try {
      ref.read(todayTasksErrorProvider.notifier).state = null;
      final restored = await _repo.restoreTask(intId);
      final list = [...state.where((t) => t.id != intId), restored];
      _sortTasks(list);
      _dateCache[_formatDateKey(_selectedDate)] = list;
      state = list;
      if (_lastDeletedTask?.id == intId) {
        _lastDeletedTask = null;
        ref.read(todayTasksLastDeletedProvider.notifier).state = null;
      }
      _log('Restored task: "${restored.title}"');
      _refreshProjectsIfLinked(restored.projectId);
      try {
        ref.read(allWorkspaceTasksProvider.notifier).refresh();
      } catch (_) {}
      return true;
    } catch (e) {
      ref.read(todayTasksErrorProvider.notifier).state = e.toString();
      return false;
    }
  }

  Future<bool> undoLastDelete() async {
    if (_lastDeletedTask == null) return false;
    return await restoreTask(_lastDeletedTask!.id);
  }

  // ── Duplicate ────────────────────────────────────────────────────────────────
  Future<void> duplicateTask(dynamic id) async {
    final intId = id is int ? id : (int.tryParse(id.toString()) ?? 0);
    final taskIndex = state.indexWhere((t) => t.id == intId);
    if (taskIndex == -1) return;

    final original = state[taskIndex];
    final copy = original.copyWith(
      id: 0,
      title: '${original.title} (Copy)',
      status: 'Pending',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    await addTask(copy);
  }

  void _refreshProjectsIfLinked(int? projectId) {
    if (projectId != null) {
      try {
        ref.read(projectsProvider.notifier).load();
      } catch (_) {}
    }
  }

  // ── Activity Logging ─────────────────────────────────────────────────────────
  void _log(String description) {
    final userName = ref.read(currentUserProvider).value?.name ?? 'Current User';
    ref.read(activityLogProvider.notifier).addLog(
          module: "Task Management",
          description: description,
          performedBy: userName,
        );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
//  All Workspace Tasks Provider (Unified Tasks across all dates for Slack & Jira)
// ═══════════════════════════════════════════════════════════════════════════════

final allWorkspaceTasksProvider =
    StateNotifierProvider<AllWorkspaceTasksNotifier, List<TodayTask>>((ref) {
  return AllWorkspaceTasksNotifier(ref);
});

class AllWorkspaceTasksNotifier extends StateNotifier<List<TodayTask>> {
  AllWorkspaceTasksNotifier(this.ref) : super([]) {
    refresh();
  }

  final Ref ref;
  final _repo = TaskRepository.instance;

  Future<void> refresh() async {
    try {
      final tasks = await _repo.getAllTasks();
      tasks.sort((a, b) {
        if (a.isCompleted && !b.isCompleted) return 1;
        if (!a.isCompleted && b.isCompleted) return -1;
        return b.id.compareTo(a.id);
      });
      state = tasks;
    } catch (_) {}
  }
}
