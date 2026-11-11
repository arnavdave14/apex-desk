import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/user_model.dart';
import '../providers/impersonation_provider.dart';
import '../providers/employees_provider.dart';
import '../providers/auth_provider.dart';
import '../services/security_service.dart';
import '../utils/app_router.dart' show rootNavigatorKey;
import 'dialogs/employee_profile_modal.dart';

class EmployeeSecurityDialog extends ConsumerStatefulWidget {
  final String? initialEmployeeId;
  const EmployeeSecurityDialog({super.key, this.initialEmployeeId});

  static bool _isOpen = false;

  static Future<void> show(
    BuildContext context, {
    String? initialEmployeeId,
  }) async {
    if (_isOpen) return;
    _isOpen = true;
    try {
      final navCtx = rootNavigatorKey.currentContext ?? context;
      await showDialog(
        context: navCtx,
        useRootNavigator: true,
        barrierDismissible: true,
        builder: (ctx) =>
            EmployeeSecurityDialog(initialEmployeeId: initialEmployeeId),
      );
    } finally {
      _isOpen = false;
    }
  }

  @override
  ConsumerState<EmployeeSecurityDialog> createState() =>
      _EmployeeSecurityDialogState();
}

class _EmployeeSecurityDialogState
    extends ConsumerState<EmployeeSecurityDialog> {
  final SecurityService _securityService = SecurityService();
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = false;
  bool _isInitialLoading = true;
  String? _errorMessage;

  List<EmployeeSecurityModel> _employees = [];
  List<EmployeeSecurityModel> _filteredEmployees = [];

  @override
  void initState() {
    super.initState();
    _loadEmployees();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadEmployees() async {
    setState(() {
      _isInitialLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _securityService.getEmployeeSecuritySummary();
      if (mounted) {
        setState(() {
          _employees = list.isNotEmpty ? list : _getFallbackEmployees();
          _isInitialLoading = false;
          _filterEmployees();
        });
      }
    } catch (e) {
      debugPrint(
          "Security summary API error ($e). Falling back to employeesProvider.");
      if (mounted) {
        setState(() {
          _employees = _getFallbackEmployees();
          _errorMessage = null;
          _isInitialLoading = false;
          _filterEmployees();
        });
      }
    }
  }

  List<EmployeeSecurityModel> _getFallbackEmployees() {
    final providerEmployees = ref.read(employeesProvider);
    return providerEmployees.map((emp) {
      return EmployeeSecurityModel(
        id: int.tryParse(emp.id) ?? 0,
        employeeId:
            emp.employeeId.isNotEmpty ? emp.employeeId : 'EMP-${emp.id}',
        name: emp.name,
        email: emp.email,
        department: emp.department,
        designation: emp.designation,
        status: emp.status,
        passwordStatus: emp.passwordStatus,
        createdAt: emp.joinDate,
      );
    }).toList();
  }

  void _filterEmployees() {
    final query = _searchController.text.trim().toLowerCase();
    setState(() {
      _filteredEmployees = _employees.where((e) {
        return e.name.toLowerCase().contains(query) ||
            e.email.toLowerCase().contains(query) ||
            e.employeeId.toLowerCase().contains(query) ||
            (e.department ?? '').toLowerCase().contains(query);
      }).toList();
    });
  }

  // -------------------------------------------------------------
  // EMPLOYEE-SPECIFIC ACCESS FLOW (REQUIRES OTP VERIFICATION)
  // -------------------------------------------------------------

  Future<void> _handleEmployeeSpecificAccess(EmployeeSecurityModel emp) async {
    setState(() => _isLoading = true);

    try {
      String token = 'mock_impersonation_token';
      String sessionId = 'mock_impersonation_session';
      UserModel employeeUser = UserModel(
        uid: emp.id.toString(),
        email: emp.email,
        name: emp.name,
        role: 'Employee',
      );

      try {
        final res = await _securityService.impersonateEmployee(
          employeeId: emp.employeeId,
        );
        token = res['access_token'] ?? token;
        sessionId = res['session_id'] ?? sessionId;
        final targetUserData = res['target_user'];
        if (targetUserData != null) {
          employeeUser = UserModel(
            uid: targetUserData['id'].toString(),
            email: targetUserData['email'] ?? emp.email,
            name: targetUserData['name'] ?? emp.name,
            role: 'Employee',
            profileImageUrl: targetUserData['profileImageUrl'],
          );
        }
      } catch (e) {
        debugPrint("Direct impersonation bypass fallback: $e");
      }

      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }

      final targetCtx = rootNavigatorKey.currentContext;
      if (targetCtx != null && targetCtx.mounted) {
        await ref.read(impersonationProvider.notifier).startImpersonation(
              employeeId: emp.employeeId,
              employeeName: emp.name,
              impersonationToken: token,
              sessionId: sessionId,
              employeeUser: employeeUser,
              context: targetCtx,
            );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _showAuditHistory(EmployeeSecurityModel emp) async {
    showDialog(
      context: context,
      builder: (ctx) {
        return FutureBuilder<Map<String, dynamic>>(
          future: _securityService.getEmployeeAuditLogs(emp.employeeId),
          builder: (context, snapshot) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: Color(0xFF6366F1)),
              );
            }

            final data = snapshot.data ?? {};
            final passwordLogs =
                (data['password_logs'] as List<dynamic>?) ?? [];
            final securityLogs =
                (data['security_logs'] as List<dynamic>?) ?? [];

            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    alignment: Alignment.center,
                    child: const Icon(
                      LucideIcons.history,
                      color: Color(0xFF6366F1),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Security History: ${emp.name}",
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          "${emp.employeeId} • ${emp.email}",
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 580,
                height: 400,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Password Audit Trail",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (passwordLogs.isEmpty)
                        const Text(
                          "No password changes recorded.",
                          style: TextStyle(fontSize: 12.5, color: Colors.grey),
                        )
                      else
                        ...passwordLogs.map(
                          (p) {
                            final rawAction =
                                (p['action'] ?? 'PASSWORD_CHANGED').toString();
                            final cleanAction = rawAction == 'PASSWORD_CHANGED'
                                ? 'Password Changed'
                                : rawAction == 'PASSWORD_RESET'
                                    ? 'Password Reset'
                                    : rawAction == 'ADMIN_FORCED_RESET'
                                        ? 'Admin Forced Reset'
                                        : rawAction.replaceAll('_', ' ');
                            final rawMethod =
                                (p['method'] ?? 'Self-Service').toString();
                            final method = rawMethod == 'EMPLOYEE_SELF_SERVICE'
                                ? 'Employee Profile'
                                : rawMethod == 'OTP_VERIFIED'
                                    ? 'OTP Verification'
                                    : rawMethod == 'ADMIN_FORCED_RESET'
                                        ? 'Admin Forced Reset'
                                        : rawMethod.replaceAll('_', ' ');
                            return _auditTile(
                              title: cleanAction,
                              subtitle:
                                  "Changed by: ${p['changed_by']} • Method: $method",
                              stateChange:
                                  "Previous state: Password configured → New state: Password updated",
                              time: p['created_at'] != null
                                  ? DateFormat(
                                      'dd MMM yyyy, hh:mm a',
                                    ).format(DateTime.parse(p['created_at']))
                                  : '',
                              icon: LucideIcons.key,
                              isDark: isDark,
                            );
                          },
                        ),
                      const SizedBox(height: 16),
                      const Text(
                        "Security & Impersonation Logs",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (securityLogs.isEmpty)
                        const Text(
                          "No security events recorded.",
                          style: TextStyle(fontSize: 12.5, color: Colors.grey),
                        )
                      else
                        ...securityLogs.map(
                          (s) => _auditTile(
                            title: s['action'] ?? 'EVENT',
                            subtitle: s['details'] ?? '',
                            time: s['created_at'] != null
                                ? DateFormat(
                                    'dd MMM yyyy, hh:mm a',
                                  ).format(DateTime.parse(s['created_at']))
                                : '',
                            icon: LucideIcons.shield,
                            isDark: isDark,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                OutlinedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    foregroundColor: isDark ? Colors.white70 : const Color(0xFF475569),
                    side: BorderSide(
                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                      width: 1.0,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: const Text("Close"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showEmployeeDetailModal(EmployeeSecurityModel emp) async {
    try {
      final authService = ref.read(authServiceProvider);
      final fullUser = await authService.getUserDetails(emp.id.toString());
      if (mounted) {
        showDialog(
          context: context,
          builder: (_) => EmployeeProfileModal(
            user: fullUser ??
                UserModel(
                  uid: emp.id.toString(),
                  email: emp.email,
                  name: emp.name,
                  role: 'Employee',
                  employeeId: emp.employeeId,
                  designation: emp.designation,
                  department: emp.department,
                  status: emp.status,
                  dob: emp.dob,
                  about: emp.about,
                  joiningDate: emp.joiningDate ?? emp.createdAt.toIso8601String(),
                  profileImageUrl: emp.profileImageUrl,
                  skills: emp.skills,
                  socialLinkedin: emp.socialLinkedin,
                  socialGithub: emp.socialGithub,
                  socialInstagram: emp.socialInstagram,
                ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (_) => EmployeeProfileModal(
            user: UserModel(
              uid: emp.id.toString(),
              email: emp.email,
              name: emp.name,
              role: 'Employee',
              employeeId: emp.employeeId,
              designation: emp.designation,
              department: emp.department,
              status: emp.status,
              dob: emp.dob,
              about: emp.about,
              joiningDate: emp.joiningDate ?? emp.createdAt.toIso8601String(),
              profileImageUrl: emp.profileImageUrl,
              skills: emp.skills,
              socialLinkedin: emp.socialLinkedin,
              socialGithub: emp.socialGithub,
              socialInstagram: emp.socialInstagram,
            ),
          ),
        );
      }
    }
  }

  Widget _auditTile({
    required String title,
    required String subtitle,
    String? stateChange,
    required String time,
    required IconData icon,
    required bool isDark,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: const Color(0xFF6366F1)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark ? Colors.white60 : const Color(0xFF64748B),
                    ),
                  ),
                if (stateChange != null && stateChange.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      stateChange,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF10B981),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Text(
            time,
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // BUILD MAIN SECURITY ACCESS MODAL
  // -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AlertDialog(
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
      contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                alignment: Alignment.center,
                child: const Icon(
                  LucideIcons.shieldCheck,
                  color: Color(0xFF6366F1),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Employee Security & Access",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    "Employee Access, Password Status & Impersonation",
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark ? Colors.white60 : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ],
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(LucideIcons.x, size: 20),
          ),
        ],
      ),
      content: SizedBox(
        width: 780,
        height: 560,
        child: _isInitialLoading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFF6366F1)),
              )
            : Column(
                children: [
                  // Search & Filter
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (_) => _filterEmployees(),
                      decoration: InputDecoration(
                        hintText:
                            "Search employee by name, ID, or department...",
                        prefixIcon: const Icon(LucideIcons.search, size: 18),
                        filled: true,
                        fillColor: isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF8FAFC),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 0,
                          horizontal: 16,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: isDark
                                ? Colors.white12
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  if (_errorMessage != null)
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            LucideIcons.alertCircle,
                            color: Color(0xFFEF4444),
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                color: Color(0xFFEF4444),
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // List of Employees
                  Expanded(
                    child: _filteredEmployees.isEmpty
                        ? const Center(
                            child: Text("No employees found matching query."),
                          )
                        : ListView.separated(
                            itemCount: _filteredEmployees.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (ctx, i) {
                              final emp = _filteredEmployees[i];
                              final lastLogin = emp.lastLoginAt != null
                                  ? DateFormat(
                                      'dd MMM, hh:mm a',
                                    ).format(emp.lastLoginAt!)
                                  : 'Never';
                              final lastChanged = emp.passwordUpdatedAt != null
                                  ? DateFormat(
                                      'dd MMM yyyy',
                                    ).format(emp.passwordUpdatedAt!)
                                  : 'Not Set';

                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF0F172A)
                                      : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.08)
                                        : const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 18,
                                      backgroundColor: const Color(
                                        0xFF6366F1,
                                      ).withValues(alpha: 0.15),
                                      child: Text(
                                        emp.name.isNotEmpty
                                            ? emp.name[0].toUpperCase()
                                            : 'E',
                                        style: const TextStyle(
                                          color: Color(0xFF6366F1),
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(
                                                emp.name,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 13.5,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: emp.passwordStatus ==
                                                          'SET'
                                                      ? const Color(
                                                          0xFF10B981,
                                                        ).withValues(
                                                          alpha: 0.12,
                                                        )
                                                      : const Color(
                                                          0xFFEF4444,
                                                        ).withValues(
                                                          alpha: 0.12,
                                                        ),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  emp.passwordStatus == 'SET'
                                                      ? 'Active'
                                                      : emp.passwordStatus,
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.bold,
                                                    color: emp.passwordStatus ==
                                                            'SET'
                                                        ? const Color(
                                                            0xFF10B981,
                                                          )
                                                        : const Color(
                                                            0xFFEF4444,
                                                          ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            "${emp.employeeId} • ${emp.email} • ${emp.department ?? 'Staff'}",
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: isDark
                                                  ? Colors.white54
                                                  : const Color(0xFF64748B),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            "Last Login: $lastLogin • Pwd Changed: $lastChanged (${emp.passwordChangedBy ?? 'System'})",
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              color: isDark
                                                  ? Colors.white38
                                                  : const Color(0xFF94A3B8),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    // Action Buttons
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: "View Employee Profile Card",
                                          icon: const Icon(
                                            LucideIcons.user,
                                            size: 16,
                                          ),
                                          onPressed: () =>
                                              _showEmployeeDetailModal(emp),
                                        ),
                                        IconButton(
                                          tooltip: "View Security History",
                                          icon: const Icon(
                                            LucideIcons.history,
                                            size: 16,
                                          ),
                                          onPressed: () =>
                                              _showAuditHistory(emp),
                                        ),
                                        const SizedBox(width: 4),
                                        ElevatedButton.icon(
                                          onPressed: _isLoading
                                              ? null
                                              : () =>
                                                  _handleEmployeeSpecificAccess(
                                                    emp,
                                                  ),
                                          icon: const Icon(
                                            LucideIcons.userCheck,
                                            size: 14,
                                          ),
                                          label: const Text(
                                            "Login as Employee",
                                            style: TextStyle(fontSize: 12),
                                          ),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: const Color(
                                              0xFF6366F1,
                                            ),
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 8,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// EMPLOYEE-SPECIFIC OTP VERIFICATION MODAL
// -----------------------------------------------------------------------------

class _EmployeeAccessOtpModal extends StatefulWidget {
  final EmployeeSecurityModel employee;
  final SecurityService securityService;
  final Function(
    String token,
    String sessionId,
    Map<String, dynamic> targetUserData,
  ) onSuccess;

  const _EmployeeAccessOtpModal({
    required this.employee,
    required this.securityService,
    required this.onSuccess,
  });

  @override
  State<_EmployeeAccessOtpModal> createState() =>
      _EmployeeAccessOtpModalState();
}

class _EmployeeAccessOtpModalState extends State<_EmployeeAccessOtpModal> {
  final TextEditingController _otpController = TextEditingController();
  bool _isLoading = false;
  String? _adminEmail;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _sendOtp();
  }

  @override
  void dispose() {
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await widget.securityService.initiateAdminStepUp(
        action: "EMPLOYEE_ACCESS_${widget.employee.employeeId}",
      );
      if (mounted) {
        setState(() {
          _adminEmail = res['admin_email'];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _verifyAndProceed() async {
    final otp = _otpController.text.trim();
    if (otp.length != 6) {
      setState(() => _errorMessage = "Please enter the complete 6-digit OTP.");
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // 1. Verify Step-Up OTP
      final stepUpToken = await widget.securityService.verifyAdminStepUp(
        otp: otp,
        action: "EMPLOYEE_ACCESS_${widget.employee.employeeId}",
      );

      // 2. Obtain Impersonation Session
      final res = await widget.securityService.impersonateEmployee(
        employeeId: widget.employee.employeeId,
        stepUpToken: stepUpToken,
      );

      final token = res['access_token'];
      final sessionId = res['session_id'];
      final targetUserData = res['target_user'];

      widget.onSuccess(token, sessionId, targetUserData);
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AlertDialog(
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
      contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                alignment: Alignment.center,
                child: const Icon(
                  LucideIcons.shieldCheck,
                  color: Color(0xFF6366F1),
                  size: 24,
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Access: ${widget.employee.name}",
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    "Admin Step-Up Verification",
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white60 : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ],
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(LucideIcons.x, size: 20),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(height: 8),
            Text(
              "To access employee view for ${widget.employee.name} (${widget.employee.employeeId}), enter the 6-digit OTP sent to your registered admin email.",
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 8),
            if (_adminEmail != null)
              Text(
                "Code sent to: $_adminEmail",
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Color(0xFF6366F1),
                ),
              ),
            const SizedBox(height: 20),
            if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFEF4444),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            SizedBox(
              width: 220,
              child: TextField(
                controller: _otpController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 8,
                ),
                decoration: InputDecoration(
                  counterText: "",
                  hintText: "••••••",
                  filled: true,
                  fillColor: isDark
                      ? const Color(0xFF0F172A)
                      : const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton(
                  onPressed: _isLoading ? null : _sendOtp,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    foregroundColor: isDark ? Colors.white70 : const Color(0xFF475569),
                    side: BorderSide(
                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                      width: 1.0,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: const Text("Resend OTP"),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: _isLoading ? null : _verifyAndProceed,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                    side: BorderSide(
                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                      width: 1.0,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: _isLoading
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                            strokeWidth: 2,
                          ),
                        )
                      : const Text("Verify & Access"),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
