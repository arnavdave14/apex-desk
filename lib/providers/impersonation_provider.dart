import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateNotifier, StateNotifierProvider;
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../services/api_config.dart';
import '../services/admin_session_manager.dart';
import 'auth_provider.dart';
import 'attendance_provider.dart';
import 'today_tasks_provider.dart';
import 'leave_provider.dart';
import 'profile_provider.dart';
import 'employees_provider.dart';

class ImpersonationState {
  final bool isImpersonating;
  final String? originalAdminToken;
  final String? originalAdminSessionId;
  final String? originalAdminUserId;
  final String? impersonatedEmployeeId;
  final String? impersonatedEmployeeName;

  const ImpersonationState({
    this.isImpersonating = false,
    this.originalAdminToken,
    this.originalAdminSessionId,
    this.originalAdminUserId,
    this.impersonatedEmployeeId,
    this.impersonatedEmployeeName,
  });

  ImpersonationState copyWith({
    bool? isImpersonating,
    String? originalAdminToken,
    String? originalAdminSessionId,
    String? originalAdminUserId,
    String? impersonatedEmployeeId,
    String? impersonatedEmployeeName,
  }) {
    return ImpersonationState(
      isImpersonating: isImpersonating ?? this.isImpersonating,
      originalAdminToken: originalAdminToken ?? this.originalAdminToken,
      originalAdminSessionId: originalAdminSessionId ?? this.originalAdminSessionId,
      originalAdminUserId: originalAdminUserId ?? this.originalAdminUserId,
      impersonatedEmployeeId: impersonatedEmployeeId ?? this.impersonatedEmployeeId,
      impersonatedEmployeeName: impersonatedEmployeeName ?? this.impersonatedEmployeeName,
    );
  }
}

class ImpersonationNotifier extends StateNotifier<ImpersonationState> {
  final Ref ref;

  ImpersonationNotifier(this.ref) : super(const ImpersonationState()) {
    _restoreFromStorage();
  }

  static const _backupAdminTokenKey = 'backup_admin_token';
  static const _backupAdminSessionKey = 'backup_admin_session_id';
  static const _backupAdminUserKey = 'backup_admin_user_id';
  static const _impEmployeeIdKey = 'impersonated_employee_id';
  static const _impEmployeeNameKey = 'impersonated_employee_name';

  Future<void> _restoreFromStorage() async {
    final prefs = await SharedPreferences.getInstance();
    final backupToken = prefs.getString(_backupAdminTokenKey);
    final empId = prefs.getString(_impEmployeeIdKey);
    final empName = prefs.getString(_impEmployeeNameKey);

    if (backupToken != null && empId != null) {
      state = ImpersonationState(
        isImpersonating: true,
        originalAdminToken: backupToken,
        originalAdminSessionId: prefs.getString(_backupAdminSessionKey),
        originalAdminUserId: prefs.getString(_backupAdminUserKey),
        impersonatedEmployeeId: empId,
        impersonatedEmployeeName: empName,
      );
    }
  }

  Future<void> startImpersonation({
    required String employeeId,
    required String employeeName,
    required String impersonationToken,
    required String sessionId,
    required UserModel employeeUser,
    required BuildContext context,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final currentAdminToken = prefs.getString('jwt_token');
    final currentAdminSession = prefs.getString('active_session_id');
    final currentAdminUid = prefs.getString('active_user_id');

    // 1. Back up Admin Credentials
    if (currentAdminToken != null) {
      await prefs.setString(_backupAdminTokenKey, currentAdminToken);
    }
    if (currentAdminSession != null) {
      await prefs.setString(_backupAdminSessionKey, currentAdminSession);
    }
    if (currentAdminUid != null) {
      await prefs.setString(_backupAdminUserKey, currentAdminUid);
    }
    await prefs.setString(_impEmployeeIdKey, employeeId);
    await prefs.setString(_impEmployeeNameKey, employeeName);

    // 2. Pause admin session monitoring while in impersonation
    AdminSessionManager.instance.stopMonitoring();

    // 3. Switch active token to Impersonation token
    await prefs.setString('jwt_token', impersonationToken);
    await prefs.setString('active_session_id', sessionId);
    await prefs.setString('active_user_id', employeeUser.uid);

    ref.read(currentUserProvider.notifier).setMockUser(employeeUser);

    // Invalidate user-scoped providers so that stale state from previous user is wiped
    ref.invalidate(attendanceProvider);
    ref.invalidate(todayTasksProvider);
    ref.invalidate(employeeLeavesProvider);
    ref.invalidate(employeeProfileProvider);

    state = ImpersonationState(
      isImpersonating: true,
      originalAdminToken: currentAdminToken,
      originalAdminSessionId: currentAdminSession,
      originalAdminUserId: currentAdminUid,
      impersonatedEmployeeId: employeeId,
      impersonatedEmployeeName: employeeName,
    );

    // Defer navigation by one frame so the two state changes above
    // (setMockUser + ImpersonationState) are committed and flushed before
    // GoRouter replaces the route tree.  Navigating synchronously here causes
    // the Admin DashboardShell to deactivate while the MouseTracker is still
    // dispatching a device-update, which triggers !_debugDuringDeviceUpdate.
    if (context.mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.go('/employee');
      });
    }
  }

  Future<void> exitImpersonation(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final impToken = prefs.getString('jwt_token');

    // 1. Tell backend to end impersonation session
    try {
      if (impToken != null) {
        await http.post(
          Uri.parse('${ApiConfig.baseUrl}/admin/impersonation/exit'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $impToken',
          },
        ).timeout(const Duration(seconds: 3));
      }
    } catch (_) {}

    // 2. Restore Admin Credentials
    final backupToken = prefs.getString(_backupAdminTokenKey);
    final backupSession = prefs.getString(_backupAdminSessionKey);
    final backupUid = prefs.getString(_backupAdminUserKey);

    if (backupToken != null) {
      await prefs.setString('jwt_token', backupToken);
    }
    if (backupSession != null) {
      await prefs.setString('active_session_id', backupSession);
    }
    if (backupUid != null) {
      await prefs.setString('active_user_id', backupUid);
      await ref.read(currentUserProvider.notifier).fetchUser(backupUid);
    }

    // Clean up backup keys
    await prefs.remove(_backupAdminTokenKey);
    await prefs.remove(_backupAdminSessionKey);
    await prefs.remove(_backupAdminUserKey);
    await prefs.remove(_impEmployeeIdKey);
    await prefs.remove(_impEmployeeNameKey);

    // 3. Resume Admin Session monitoring
    if (backupToken != null) {
      AdminSessionManager.instance.startMonitoring(backupToken, backupSession);
    }

    state = const ImpersonationState(isImpersonating: false);

    // Invalidate user-scoped providers to clear impersonated session state
    ref.invalidate(attendanceProvider);
    ref.invalidate(todayTasksProvider);
    ref.invalidate(employeeLeavesProvider);
    ref.invalidate(employeeProfileProvider);
    ref.invalidate(employeesProvider);

    if (context.mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          context.go('/admin/employees');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text("Exited employee view. Returned to Admin Panel."),
              backgroundColor: const Color(0xFF10B981),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          );
        }
      });
    }
  }
}

final impersonationProvider =
    StateNotifierProvider<ImpersonationNotifier, ImpersonationState>((ref) {
  return ImpersonationNotifier(ref);
});
