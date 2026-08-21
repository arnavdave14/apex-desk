import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/task_service.dart';
import '../models/task_model.dart';
import '../models/user_model.dart';

final taskServiceProvider = Provider<TaskService>((ref) {
  return TaskService();
});

final employeeTasksProvider = StreamProvider.family<List<TaskModel>, String>((
  ref,
  employeeUid,
) {
  final taskService = ref.watch(taskServiceProvider);
  return taskService.streamTasksForEmployee(employeeUid);
});

final employeeTasksByNameProvider =
    StreamProvider.family<List<TaskModel>, String>((ref, employeeName) {
      final taskService = ref.watch(taskServiceProvider);
      return taskService.streamTasksForEmployeeByName(employeeName);
    });

final employeesListProvider = FutureProvider<List<UserModel>>((ref) async {
  final taskService = ref.watch(taskServiceProvider);
  return taskService.getEmployees();
});
