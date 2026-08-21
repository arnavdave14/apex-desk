import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../models/today_task_model.dart';
import '../repositories/task_repository.dart';
import 'activity_log_provider.dart';
import '../mock/demo_tasks.dart';

// ═══════════════════════════════════════════════════════════════════════════════
//  Main Provider
// ═══════════════════════════════════════════════════════════════════════════════

final todayTasksProvider =
    StateNotifierProvider<TodayTasksNotifier, List<TodayTask>>((ref) {
      return TodayTasksNotifier(ref);
    });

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
//  Notifier — all mutations go through TaskRepository
// ═══════════════════════════════════════════════════════════════════════════════

class TodayTasksNotifier extends StateNotifier<List<TodayTask>> {
  TodayTasksNotifier(this.ref) : super([]) {
    _load();
  }

  final Ref ref;
  final _repo = TaskRepository.instance;

  // ── Load ─────────────────────────────────────────────────────────────────────

  Future<void> _load() async {
    final tasks = await _repo.getAllTasks();
    if (tasks.isEmpty || tasks.length < 3) {
      await _seedDummyTasks();
      return;
    }
    _sortTasks(tasks);
    state = tasks;
  }

  Future<void> _seedDummyTasks() async {
    final dummyTasks = DemoTasksData.getTodayTasks();

    for (final task in dummyTasks) {
      await _repo.insertTask(task);
    }
    
    // Create a mutable copy of the list before sorting
    final mutableTasks = List<TodayTask>.from(dummyTasks);
    _sortTasks(mutableTasks);
    state = mutableTasks;
  }

  Future<void> refresh() async => _load();

  // ── Sort ─────────────────────────────────────────────────────────────────────
  //
  // 6-level order (spec):
  //   1. Overdue      (Pending/InProgress + dueDate < now)
  //   2. High         priority (active)
  //   3. Due Today    (active)
  //   4. Medium       priority (active)
  //   5. Low          priority (active)
  //   6. Completed

  void _sortTasks(List<TodayTask> tasks) {
    tasks.sort((a, b) {
      // Completed always sink to bottom
      if (a.isCompleted && !b.isCompleted) return 1;
      if (!a.isCompleted && b.isCompleted) return -1;

      // Both completed: sort by updatedAt descending
      if (a.isCompleted && b.isCompleted) {
        return b.updatedAt.compareTo(a.updatedAt);
      }

      // Active tasks: rank by bucket
      int rank(TodayTask t) {
        if (t.isOverdue) return 1;
        if (t.priority == 'High') return 2;
        if (t.isDueToday) return 3;
        if (t.priority == 'Medium') return 4;
        return 5; // Low
      }

      final ra = rank(a), rb = rank(b);
      if (ra != rb) return ra.compareTo(rb);

      // Within same bucket: earlier due date first
      if (a.dueDate != null && b.dueDate != null) {
        return a.dueDate!.compareTo(b.dueDate!);
      }
      if (a.dueDate != null) return -1;
      if (b.dueDate != null) return 1;

      // Fallback: most recently created first
      return b.createdAt.compareTo(a.createdAt);
    });
  }

  // ── Add ──────────────────────────────────────────────────────────────────────

  Future<void> addTask(TodayTask task) async {
    await _repo.insertTask(task);
    final list = [...state, task];
    _sortTasks(list);
    state = list;
    _log('Added task: "${task.title}"');
  }

  // ── Update ───────────────────────────────────────────────────────────────────

  Future<void> updateTask(TodayTask updatedTask) async {
    await _repo.updateTask(updatedTask);
    final list = state
        .map((t) => t.id == updatedTask.id ? updatedTask : t)
        .toList();
    _sortTasks(list);
    state = list;
    _log('Updated task: "${updatedTask.title}"');
  }

  // ── Status Mutations ─────────────────────────────────────────────────────────

  /// Cycles through Pending → In Progress → Completed → Pending
  Future<void> cycleStatus(String id) async {
    final task = state.firstWhere((t) => t.id == id);
    final next = _nextStatus(task.status);
    await _applyStatus(task, next);
  }

  /// Quick toggle: Pending/In Progress ↔ Completed (used by checkbox)
  Future<void> toggleTaskStatus(String id) async {
    final task = state.firstWhere((t) => t.id == id);
    final next = task.isCompleted ? 'Pending' : 'Completed';
    await _applyStatus(task, next);
  }

  /// Explicit status set from menu
  Future<void> setStatus(String id, String newStatus) async {
    final task = state.firstWhere((t) => t.id == id);
    await _applyStatus(task, newStatus);
  }

  Future<void> _applyStatus(TodayTask task, String newStatus) async {
    await _repo.updateStatus(task.id, newStatus);
    final updated = task.copyWith(status: newStatus, updatedAt: DateTime.now());
    final list = state.map((t) => t.id == task.id ? updated : t).toList();
    _sortTasks(list);
    state = list;

    if (newStatus == 'Completed') {
      _log('Completed task: "${task.title}"');
    }
  }

  String _nextStatus(String current) {
    switch (current) {
      case 'Pending':
        return 'In Progress';
      case 'In Progress':
        return 'Completed';
      default:
        return 'Pending';
    }
  }

  // ── Delete ───────────────────────────────────────────────────────────────────

  Future<void> deleteTask(String id) async {
    final task = state.firstWhere((t) => t.id == id);
    await _repo.deleteTask(id);
    state = state.where((t) => t.id != id).toList();
    _log('Deleted task: "${task.title}"');
  }

  // ── Duplicate ────────────────────────────────────────────────────────────────

  Future<void> duplicateTask(String id) async {
    final original = state.firstWhere((t) => t.id == id);
    final copy = await _repo.duplicateTask(id);
    final list = [...state, copy];
    _sortTasks(list);
    state = list;
    _log('Duplicated task: "${original.title}"');
  }

  // ── Activity Logging ─────────────────────────────────────────────────────────

  void _log(String description) {
    ref
        .read(activityLogProvider.notifier)
        .addLog(
          module: "Task Management",
          description: description,
          performedBy: 'Current User',
        );
  }
}
