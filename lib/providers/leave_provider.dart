import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/leave_request_model.dart';
import '../services/leave_service.dart';
import 'activity_log_provider.dart';

final leaveServiceProvider = Provider<LeaveService>((ref) {
  return LeaveService();
});

class AdminLeavesNotifier extends AsyncNotifier<List<LeaveRequestModel>> {
  @override
  Future<List<LeaveRequestModel>> build() async {
    return _fetch();
  }

  Future<List<LeaveRequestModel>> _fetch() async {
    final service = ref.read(leaveServiceProvider);
    return service.getAdminLeaveRequests();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _fetch());
  }

  Future<bool> approveLeave(int id) async {
    final service = ref.read(leaveServiceProvider);
    final updated = await service.approveLeaveRequest(id);
    state = state.whenData((leaves) {
      return leaves.map((l) => l.id == id ? updated : l).toList();
    });
    try {
      ref.read(activityLogProvider.notifier).addLog(
            module: 'Leave Management',
            description:
                'Leave request for ${updated.employeeName} approved (${updated.leaveType})',
            performedBy: 'Admin',
          );
    } catch (_) {}
    return true;
  }

  Future<bool> rejectLeave(int id, String? rejectionReason) async {
    final service = ref.read(leaveServiceProvider);
    final updated = await service.rejectLeaveRequest(id, rejectionReason: rejectionReason);
    state = state.whenData((leaves) {
      return leaves.map((l) => l.id == id ? updated : l).toList();
    });
    try {
      ref.read(activityLogProvider.notifier).addLog(
            module: 'Leave Management',
            description: 'Leave request for ${updated.employeeName} rejected',
            performedBy: 'Admin',
          );
    } catch (_) {}
    return true;
  }
}

final adminLeavesProvider =
    AsyncNotifierProvider.autoDispose<AdminLeavesNotifier, List<LeaveRequestModel>>(() {
  return AdminLeavesNotifier();
});

class EmployeeLeavesNotifier extends AsyncNotifier<List<LeaveRequestModel>> {
  @override
  Future<List<LeaveRequestModel>> build() async {
    return _fetch();
  }

  Future<List<LeaveRequestModel>> _fetch() async {
    final service = ref.read(leaveServiceProvider);
    return service.getEmployeeLeaveRequests();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _fetch());
  }

  void addLeave(LeaveRequestModel leave) {
    state = state.whenData((leaves) => [leave, ...leaves]);
    try {
      ref.read(activityLogProvider.notifier).addLog(
            module: 'Leave Management',
            description: 'Applied for ${leave.leaveType} (${leave.totalDays} days)',
            performedBy: leave.employeeName.isNotEmpty ? leave.employeeName : 'Employee',
          );
    } catch (_) {}
  }

  Future<void> deleteLeave(int id) async {
    final service = ref.read(leaveServiceProvider);
    await service.deleteEmployeeLeaveRequest(id);
    state = state.whenData(
      (leaves) => leaves.where((l) => l.id != id).toList(),
    );
  }

  Future<void> updateLeave(int id, Map<String, dynamic> data) async {
    final service = ref.read(leaveServiceProvider);
    final updated = await service.updateEmployeeLeaveRequest(id, data);
    state = state.whenData(
      (leaves) => leaves.map((l) => l.id == id ? updated : l).toList(),
    );
  }
}

final employeeLeavesProvider =
    AsyncNotifierProvider.autoDispose<EmployeeLeavesNotifier, List<LeaveRequestModel>>(() {
  return EmployeeLeavesNotifier();
});

final employeeLeaveTypesProvider = FutureProvider.autoDispose<List<String>>((ref) async {
  final service = ref.watch(leaveServiceProvider);
  return service.getEmployeeLeaveTypes();
});

final adminLeaveTypesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final service = ref.watch(leaveServiceProvider);
  return service.getAdminLeaveTypes();
});

final employeeLeaveBalanceProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>?, ({int year, int month})>((ref, period) async {
  final service = ref.watch(leaveServiceProvider);
  return service.getEmployeeLeaveBalance(year: period.year, month: period.month);
});

final adminLeaveAdjustmentsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, ({int year, int month})>((ref, period) async {
  final service = ref.watch(leaveServiceProvider);
  return service.getAdminLeaveAdjustments(year: period.year, month: period.month);
});

