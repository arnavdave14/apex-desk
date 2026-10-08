import 'package:flutter_test/flutter_test.dart';
import 'package:project_office/models/today_task_model.dart';
import 'package:project_office/repositories/task_repository.dart';

void main() {
  group('TodayTask Canonical Model Tests', () {
    test('1. TodayTask.fromJson parses backend payload correctly', () {
      final json = {
        'id': 42,
        'title': 'Deploy Backend Updates',
        'description': 'Deploy FastAPI service to staging',
        'status': 'Pending',
        'priority': 'High',
        'project_id': 101,
        'assigned_to': 'emp01',
        'assigned_employee_name': 'Rahul Sharma',
        'created_by': 'admin01',
        'task_date': '2026-09-10',
        'due_date': '2026-09-10T18:30:00.000',
        'due_time': '18:30',
        'assigned_at': '2026-09-10T10:00:00.000',
        'completed_at': null,
        'is_deleted': false,
        'created_at': '2026-09-10T09:00:00.000',
        'updated_at': '2026-09-10T10:00:00.000',
      };

      final task = TodayTask.fromJson(json);

      expect(task.id, 42);
      expect(task.title, 'Deploy Backend Updates');
      expect(task.description, 'Deploy FastAPI service to staging');
      expect(task.status, 'Pending');
      expect(task.priority, 'High');
      expect(task.projectId, 101);
      expect(task.assignedTo, 'emp01');
      expect(task.assignedEmployeeName, 'Rahul Sharma');
      expect(task.createdBy, 'admin01');
      expect(task.taskDate, DateTime(2026, 9, 10));
      expect(task.dueDate, DateTime(2026, 9, 10, 18, 30));
      expect(task.dueTime, '18:30');
      expect(task.assignedAt, DateTime(2026, 9, 10, 10, 0));
      expect(task.completedAt, isNull);
      expect(task.isDeleted, isFalse);
    });

    test('2. Safe parsing of nullable new fields and defaults', () {
      final json = {
        'id': 10,
        'title': 'Personal Task Without Optional Fields',
      };

      final task = TodayTask.fromJson(json);

      expect(task.id, 10);
      expect(task.title, 'Personal Task Without Optional Fields');
      expect(task.projectId, isNull);
      expect(task.assignedTo, isNull);
      expect(task.assignedEmployeeName, '');
      expect(task.createdBy, isNull);
      expect(task.taskDate, isNull);
      expect(task.dueDate, isNull);
      expect(task.assignedAt, isNull);
      expect(task.completedAt, isNull);
      expect(task.isDeleted, isFalse);
      expect(task.priority, 'Medium');
      expect(task.status, 'Pending');
      expect(task.isPersonal, isTrue);
    });

    test('3. Integer task ID verification & string ID parsing', () {
      final fromInt = TodayTask.fromJson({'id': 99, 'title': 'Test'});
      expect(fromInt.id, 99);
      expect(fromInt.stringId, '99');

      final fromString = TodayTask.fromJson({'id': '155', 'title': 'Test'});
      expect(fromString.id, 155);
      expect(fromString.stringId, '155');
    });

    test('4. isSelfCreated ownership logic', () {
      final personalTask = TodayTask(
        id: 1,
        title: 'My Notes',
        createdBy: 'emp01',
        assignedTo: 'emp01',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      expect(personalTask.isSelfCreated('emp01'), isTrue);
      expect(personalTask.isSelfCreated('emp02'), isFalse);
      expect(personalTask.isSelfCreated(null), isFalse);
      expect(personalTask.isSelfCreated(''), isFalse);
    });

    test('5. isAdminAssigned delegation logic', () {
      final adminTask = TodayTask(
        id: 2,
        title: 'Delegated Work',
        createdBy: 'admin01',
        assignedTo: 'emp01',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      expect(adminTask.isAdminAssigned('emp01'), isTrue);
      expect(adminTask.isAdminAssigned('admin01'), isFalse);
      expect(adminTask.isAdminAssigned('emp02'), isFalse);
    });

    test('6. isCompleted and status helpers', () {
      final completedTask = TodayTask(
        id: 3,
        title: 'Finished Work',
        status: 'Completed',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      expect(completedTask.isCompleted, isTrue);
      expect(completedTask.isActive, isFalse);

      final doneTask = TodayTask(
        id: 4,
        title: 'Done Work',
        status: 'Done',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      expect(doneTask.isCompleted, isTrue);

      final pendingTask = TodayTask(
        id: 5,
        title: 'Pending Work',
        status: 'Pending',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      expect(pendingTask.isCompleted, isFalse);
      expect(pendingTask.isActive, isTrue);
      expect(pendingTask.isPending, isTrue);
    });

    test('7. isCarryOver logic for past unfinished tasks', () {
      final today = DateTime(2026, 9, 10);
      final pastDate = DateTime(2026, 9, 8);
      final futureDate = DateTime(2026, 9, 15);

      final pastPending = TodayTask(
        id: 6,
        title: 'Overdue Past Task',
        taskDate: pastDate,
        status: 'Pending',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      expect(pastPending.isCarryOver(today), isTrue);

      final pastCompleted = TodayTask(
        id: 7,
        title: 'Finished Past Task',
        taskDate: pastDate,
        status: 'Completed',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      expect(pastCompleted.isCarryOver(today), isFalse);

      final futurePending = TodayTask(
        id: 8,
        title: 'Future Task',
        taskDate: futureDate,
        status: 'Pending',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      expect(futurePending.isCarryOver(today), isFalse);
    });

    test('8. copyWith correctly updates and clears fields', () {
      final task = TodayTask(
        id: 10,
        title: 'Original Title',
        projectId: 50,
        assignedTo: 'emp01',
        completedAt: DateTime.now(),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final updated = task.copyWith(
        title: 'New Title',
        clearProjectId: true,
        clearCompletedAt: true,
      );

      expect(updated.id, 10);
      expect(updated.title, 'New Title');
      expect(updated.projectId, isNull);
      expect(updated.assignedTo, 'emp01');
      expect(updated.completedAt, isNull);
    });
  });

  group('TaskRepository Typed Exception Hierarchy Tests', () {
    test('9. TaskException status codes and messages', () {
      const authEx = TaskAuthException('Session expired');
      expect(authEx.statusCode, 401);
      expect(authEx.message, 'Session expired');

      const permEx = TaskPermissionException('Forbidden');
      expect(permEx.statusCode, 403);

      const notFoundEx = TaskNotFoundException('Not found');
      expect(notFoundEx.statusCode, 404);

      const serverEx = TaskServerException('Internal server error', statusCode: 500);
      expect(serverEx.statusCode, 500);
    });

    test('10. TaskRepository.formatDate produces YYYY-MM-DD', () {
      final d = DateTime(2026, 9, 10);
      expect(TaskRepository.formatDate(d), '2026-09-10');
    });
  });

  group('Date Cache & Optimistic Simulation Tests', () {
    test('11. In-memory date cache keying and immutability simulation', () {
      final cache = <String, List<TodayTask>>{};
      final t1 = TodayTask(
        id: 1,
        title: 'Task 1',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      final t2 = TodayTask(
        id: 2,
        title: 'Task 2',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      cache['2026-09-10'] = [t1];
      cache['2026-09-11'] = [t2];

      expect(cache.containsKey('2026-09-10'), isTrue);
      expect(cache['2026-09-10']!.first.id, 1);
      expect(cache['2026-09-11']!.first.id, 2);

      // Invalidate/update key
      cache['2026-09-10'] = [t1, t2];
      expect(cache['2026-09-10']!.length, 2);
    });

    test('12. Optimistic rollback simulation', () {
      final initialTasks = [
        TodayTask(
          id: 10,
          title: 'Initial',
          status: 'Pending',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      ];

      var state = List<TodayTask>.from(initialTasks);
      final backup = List<TodayTask>.from(state);

      // Optimistic update
      state = state.map((t) => t.copyWith(status: 'Completed')).toList();
      expect(state.first.status, 'Completed');

      // Simulated network failure -> rollback
      final serverSuccess = false;
      if (!serverSuccess) {
        state = backup;
      }
      expect(state.first.status, 'Pending');
    });
  });
}
