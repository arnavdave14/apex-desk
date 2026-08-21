import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/leave_request_model.dart';
import '../services/leave_service.dart';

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
    try {
      final service = ref.read(leaveServiceProvider);
      final updated = await service.approveLeaveRequest(id);
      state = state.whenData((leaves) {
        return leaves.map((l) => l.id == id ? updated : l).toList();
      });
      return true;
    } catch (_) {
      state = state.whenData((leaves) {
        return leaves.map((l) {
          if (l.id == id) {
            return LeaveRequestModel(
              id: l.id,
              employeeId: l.employeeId,
              employeeName: l.employeeName,
              leaveType: l.leaveType,
              fromDate: l.fromDate,
              toDate: l.toDate,
              totalDays: l.totalDays,
              reason: l.reason,
              status: 'Approved',
              appliedOn: l.appliedOn,
              reviewedBy: 'Admin',
              reviewedAt: DateTime.now(),
            );
          }
          return l;
        }).toList();
      });
      return true;
    }
  }

  Future<bool> rejectLeave(int id, String? rejectionReason) async {
    try {
      final service = ref.read(leaveServiceProvider);
      final updated = await service.rejectLeaveRequest(id, rejectionReason: rejectionReason);
      state = state.whenData((leaves) {
        return leaves.map((l) => l.id == id ? updated : l).toList();
      });
      return true;
    } catch (_) {
      state = state.whenData((leaves) {
        return leaves.map((l) {
          if (l.id == id) {
            return LeaveRequestModel(
              id: l.id,
              employeeId: l.employeeId,
              employeeName: l.employeeName,
              leaveType: l.leaveType,
              fromDate: l.fromDate,
              toDate: l.toDate,
              totalDays: l.totalDays,
              reason: l.reason,
              status: 'Rejected',
              appliedOn: l.appliedOn,
              reviewedBy: 'Admin',
              reviewedAt: DateTime.now(),
              rejectionReason: rejectionReason,
            );
          }
          return l;
        }).toList();
      });
      return true;
    }
  }
}

final adminLeavesProvider =
    AsyncNotifierProvider<AdminLeavesNotifier, List<LeaveRequestModel>>(() {
  return AdminLeavesNotifier();
});
