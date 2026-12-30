import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/set_password_screen.dart';
import '../screens/auth/create_new_password_screen.dart';
import '../screens/auth/password_reset_success_screen.dart';
import '../screens/admin/admin_profile_screen.dart';
import '../screens/admin/admin_dashboard.dart';
import '../screens/admin/admin_settings_screen.dart';
import '../screens/admin/admin_accounting_screen.dart';
import '../screens/admin/admin_reports_screen.dart';
import '../screens/admin/admin_tasks_screen.dart';
import '../screens/admin/super_vault_screen.dart';
import '../providers/auth_provider.dart';
import '../services/super_vault_service.dart';
import '../screens/shared/enterprise_slack_workspace_screen.dart';
import '../screens/employee/employee_dashboard_screen.dart';
import '../widgets/dashboard_shell.dart';
import '../widgets/employee_shell.dart';

import '../screens/admin/admin_leads_screen.dart';
import '../screens/employee/employee_leads_screen.dart';
import '../screens/employee/employee_tasks_screen.dart';
import '../screens/employee/attendance_screen.dart';
import '../screens/employee/projects_screen.dart';
import '../screens/employee/leave_screen.dart';
import '../screens/employee/salary_screen.dart';

import '../screens/employee/support_screen.dart';
import '../screens/employee/profile_screen.dart';
import '../screens/employee/notifications_screen.dart';
import '../screens/admin/admin_employees_screen.dart';
import '../screens/admin/employee_detail_screen.dart';

import '../screens/admin/admin_attendance_screen.dart';
import '../screens/admin/admin_quotations_screen.dart';
import '../screens/admin/admin_projects_screen.dart';
import '../screens/admin/admin_project_detail_screen.dart';
import '../screens/employee/employee_project_detail_screen.dart';
import '../screens/admin/admin_invoices_screen.dart';
import '../screens/admin/admin_leaves_screen.dart';
// import '../screens/admin/admin_payments_screen.dart';
import '../screens/shared/project_documents_screen.dart';
import '../screens/admin/admin_notifications_screen.dart';
import '../screens/admin/admin_documents_screen.dart';
import '../screens/shared/notes_and_reminders_screen.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);
final GlobalKey<NavigatorState> adminShellNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'adminShell');
final GlobalKey<NavigatorState> employeeShellNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'employeeShell');

const bool kDocumentsOnlyMode = bool.fromEnvironment('DOCUMENTS_ONLY', defaultValue: false);

final initialRouteProvider = Provider<String>(
  (ref) => kDocumentsOnlyMode ? '/admin/documents' : '/admin',
);

final appRouterProvider = Provider<GoRouter>((ref) {
  final initialRoute = ref.watch(initialRouteProvider);
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialRoute,
    routes: [
      GoRoute(
        path: '/',
        redirect: (context, state) => kDocumentsOnlyMode ? '/admin/documents' : '/admin',
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        redirect: (context, state) => kDocumentsOnlyMode ? '/admin/documents' : null,
        builder: (context, state) => const LoginScreen(initialIsAdmin: true),
      ),
      GoRoute(
        path: '/employee-login',
        name: 'employeeLogin',
        builder: (context, state) => const LoginScreen(initialIsAdmin: false),
      ),
      GoRoute(
        path: '/forgot-password',
        name: 'forgotPassword',
        builder: (context, state) => const LoginScreen(initialIsAdmin: true),
      ),
      GoRoute(
        path: '/signup',
        name: 'signup',
        builder: (context, state) => const LoginScreen(initialIsAdmin: true),
      ),
      GoRoute(
        path: '/otp-verification',
        name: 'otpVerification',
        builder: (context, state) => const LoginScreen(initialIsAdmin: true),
      ),
      GoRoute(
        path: '/set-password',
        name: 'setPassword',
        pageBuilder: (context, state) {
          final tempToken = state.uri.queryParameters['tempToken'] ?? '';
          final email = state.uri.queryParameters['email'] ?? '';
          return CustomTransitionPage(
            child: SetPasswordScreen(token: tempToken, email: email),
            transitionsBuilder: (context, animation, secondaryAnimation, child) {
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0.05, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            transitionDuration: const Duration(milliseconds: 300),
          );
        },
      ),
      GoRoute(
        path: '/create-new-password',
        name: 'createNewPassword',
        pageBuilder: (context, state) {
          final email = state.uri.queryParameters['email'] ?? '';
          final token = state.uri.queryParameters['token'] ?? '';
          final isAdmin = (state.uri.queryParameters['isAdmin'] ?? 'false') == 'true';
          return CustomTransitionPage(
            child: CreateNewPasswordScreen(email: email, token: token, isAdmin: isAdmin),
            transitionsBuilder: (context, animation, secondaryAnimation, child) {
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0.05, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            transitionDuration: const Duration(milliseconds: 300),
          );
        },
      ),
      GoRoute(
        path: '/password-reset-success',
        name: 'passwordResetSuccess',
        pageBuilder: (context, state) => CustomTransitionPage(
          child: const PasswordResetSuccessScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0.05, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          transitionDuration: const Duration(milliseconds: 300),
        ),
      ),
      ShellRoute(
        navigatorKey: adminShellNavigatorKey,
        builder: (context, state, child) {
          if (kDocumentsOnlyMode) {
            return child;
          }

          final navItems = [
            // Core
            NavigationItem(
              title: 'Dashboard',
              icon: Icons.dashboard_rounded,
              route: '/admin',
              group: 'Core',
              iconColor: Colors.blueGrey.shade400,
            ),
            NavigationItem(
              title: 'Leads',
              icon: Icons.leaderboard_rounded,
              route: '/admin/leads',
              group: 'Core',
              iconColor: Colors.blueGrey.shade400,
            ),
            NavigationItem(
              title: 'Projects',
              icon: Icons.folder_rounded,
              route: '/admin/projects',
              group: 'Core',
              iconColor: Colors.blueGrey.shade400,
            ),
            NavigationItem(
              title: 'Messages',
              icon: Icons.forum_rounded,
              route: '/admin/messages',
              group: 'Core',
              iconColor: Colors.blueGrey.shade400,
            ),
            NavigationItem(
              title: 'Rock',
              icon: Icons.task_alt_rounded,
              route: '/admin/tasks',
              group: 'Core',
              iconColor: Colors.blueGrey.shade400,
            ),
            // Operations
            NavigationItem(
              title: 'Attendance',
              icon: Icons.event_available_rounded,
              route: '/admin/attendance',
              group: 'Operations',
              iconColor: Colors.blueGrey.shade400,
            ),
            NavigationItem(
              title: 'Leave Requests',
              icon: Icons.event_busy_rounded,
              route: '/admin/leave-requests',
              group: 'Operations',
              iconColor: Colors.blueGrey.shade400,
            ),
            // Finance
            // Payments section removed (payments handled manually via banking)
            // NavigationItem(
            //   title: 'Payments',
            //   icon: Icons.payments_rounded,
            //   route: '/admin/payments',
            //   group: 'Finance',
            //   iconColor: Colors.blueGrey.shade400,
            // ),
            NavigationItem(
              title: 'Accounting',
              icon: Icons.account_balance_wallet_rounded,
              route: '/admin/accounting',
              group: 'Finance',
              iconColor: Colors.blueGrey.shade400,
            ),
            // System
            // Document Section intentionally hidden from navigation (kept intact, not deleted)
            // NavigationItem(
            //   title: 'Documents',
            //   icon: Icons.folder_special_rounded,
            //   route: '/admin/documents',
            //   group: 'System',
            //   iconColor: Colors.blueGrey.shade400,
            // ),
            NavigationItem(
              title: 'Employees',
              icon: Icons.people_rounded,
              route: '/admin/employees',
              group: 'System',
              iconColor: Colors.blueGrey.shade400,
              imageAsset: 'assets/images/employee_icon.png',
            ),
            NavigationItem(
              title: 'Settings',
              icon: Icons.settings_rounded,
              route: '/admin/settings',
              group: 'System',
              iconColor: Colors.blueGrey.shade400,
            ),
          ];

          return DashboardShell(
            navigationItems: navItems,
            userRole: 'Administrator',
            child: child,
          );
        },
        routes: [
          GoRoute(
            path: '/admin',
            name: 'admin',
            redirect: (context, state) => kDocumentsOnlyMode ? '/admin/documents' : null,
            builder: (context, state) => const AdminDashboard(),
          ),
          GoRoute(
            path: '/admin/profile',
            name: 'adminProfile',
            builder: (context, state) => const AdminProfileScreen(),
          ),
          GoRoute(
            path: '/admin/settings',
            name: 'adminSettings',
            builder: (context, state) => const AdminSettingsScreen(),
          ),
          GoRoute(
            path: '/admin/accounting',
            name: 'adminAccounting',
            builder: (context, state) => const AdminAccountingScreen(),
          ),
          GoRoute(
            path: '/admin/employees',
            builder: (context, state) => AdminEmployeesScreen(
              targetId: state.uri.queryParameters['targetId'],
            ),
          ),
          GoRoute(
            path: '/admin/notifications',
            builder: (context, state) => const AdminNotificationsScreen(),
          ),
          GoRoute(
            path: '/admin/employees/:id',
            builder: (context, state) {
              final emp = state.extra as Employee?;
              return EmployeeDetailScreen(
                employeeId: state.pathParameters['id']!,
                employee: emp,
              );
            },
          ),
          GoRoute(
            path: '/admin/attendance',
            builder: (context, state) => AdminAttendanceScreen(
              targetId: state.uri.queryParameters['targetId'],
            ),
          ),
          GoRoute(
            path: '/admin/leaves',
            builder: (context, state) => AdminLeavesScreen(
              targetId: state.uri.queryParameters['targetId'],
            ),
          ),
          GoRoute(
            path: '/admin/leave-requests',
            name: 'adminLeaveRequests',
            builder: (context, state) => AdminLeavesScreen(
              targetId: state.uri.queryParameters['targetId'],
            ),
          ),

          GoRoute(
            path: '/admin/leads',
            name: 'adminLeads',
            builder: (context, state) => AdminLeadsScreen(
              targetId: state.uri.queryParameters['targetId'],
            ),
          ),
          GoRoute(
            path: '/admin/quotations',
            name: 'adminQuotations',
            builder: (context, state) => const AdminQuotationsScreen(),
          ),
          GoRoute(
            path: '/admin/projects',
            name: 'adminProjects',
            builder: (context, state) => AdminProjectsScreen(
              targetId: state.uri.queryParameters['targetId'],
            ),
          ),

          GoRoute(
            path: '/admin/projects/:projectId',
            name: 'adminProjectDetail',
            builder: (context, state) => AdminProjectDetailScreen(
              projectId: state.pathParameters['projectId']!,
            ),
          ),
          GoRoute(
            path: '/admin/projects/:projectId/documents',
            name: 'adminProjectDocuments',
            builder: (context, state) => ProjectDocumentsScreen(
              projectId: state.pathParameters['projectId']!,
              projectName: state.uri.queryParameters['projectName'] ?? '',
            ),
          ),
          GoRoute(
            path: '/admin/invoices',
            name: 'adminInvoices',
            builder: (context, state) => const AdminInvoicesScreen(),
          ),
          // Payments section removed (redirects to reports/accounting)
          GoRoute(
            path: '/admin/payments',
            name: 'adminPayments',
            redirect: (context, state) => '/admin/reports',
          ),
          GoRoute(
            path: '/admin/reports',
            name: 'adminReports',
            builder: (context, state) => const AdminReportsScreen(),
          ),
          GoRoute(
            path: '/admin/tasks',
            name: 'adminTasks',
            builder: (context, state) => const AdminTasksScreen(),
          ),
          GoRoute(
            path: '/admin/messages',
            name: 'adminMessages',
            builder: (context, state) {
              final targetId = state.uri.queryParameters['targetId'] ?? state.uri.queryParameters['projectId'];
              return EnterpriseSlackWorkspaceScreen(
                isAdmin: true,
                initialProjectId: targetId != null ? int.tryParse(targetId) : null,
              );
            },
          ),
          GoRoute(
            path: '/admin/notes',
            name: 'adminNotes',
            builder: (context, state) => const NotesAndRemindersScreen(isAdmin: true),
          ),
          GoRoute(
            path: '/admin/documents',
            name: 'adminDocuments',
            builder: (context, state) => const AdminDocumentsScreen(),
          ),
          GoRoute(
            path: '/admin/support',
            name: 'adminSupport',
            builder: (context, state) {
              final initialChatUserId =
                  state.uri.queryParameters['initialChatUserId'];
              return SupportScreen(initialChatUserId: initialChatUserId);
            },
          ),
        ],
      ),
      GoRoute(
        path: '/super-vault',
        name: 'superVault',
        redirect: (context, state) {
          final user = ref.read(currentUserProvider).asData?.value;
          if (!isSuperVaultAllowed(user?.email)) {
            return '/admin';
          }
          return null;
        },
        builder: (context, state) => const SuperVaultScreen(),
      ),
      ShellRoute(
        navigatorKey: employeeShellNavigatorKey,
        builder: (context, state, child) => EmployeeShell(child: child),
        routes: [
          GoRoute(
            path: '/employee',
            name: 'employee',
            builder: (context, state) => const EmployeeDashboardScreen(),
          ),
          GoRoute(
            path: '/employee/dashboard',
            builder: (context, state) => const EmployeeDashboardScreen(),
          ),
          GoRoute(
            path: '/employee/leads',
            name: 'employeeLeads',
            builder: (context, state) => EmployeeLeadsScreen(
              targetId: state.uri.queryParameters['targetId'],
            ),
          ),
          GoRoute(
            path: '/employee/attendance',
            builder: (context, state) => const AttendanceScreen(),
          ),
          GoRoute(
            path: '/employee/tasks',
            builder: (context, state) => const EmployeeTasksScreen(),
          ),
          GoRoute(
            path: '/employee/messages',
            name: 'employeeMessages',
            builder: (context, state) {
              final targetId = state.uri.queryParameters['targetId'] ?? state.uri.queryParameters['projectId'];
              return EnterpriseSlackWorkspaceScreen(
                isAdmin: false,
                initialProjectId: targetId != null ? int.tryParse(targetId) : null,
              );
            },
          ),
          GoRoute(
            path: '/employee/notes',
            name: 'employeeNotes',
            builder: (context, state) => const NotesAndRemindersScreen(isAdmin: false),
          ),
          GoRoute(
            path: '/employee/projects',
            builder: (context, state) => const ProjectsScreen(),
          ),
          GoRoute(
            path: '/employee/projects/:projectId',
            builder: (context, state) => EmployeeProjectDetailScreen(
              projectId: state.pathParameters['projectId']!,
            ),
          ),
          GoRoute(
            path: '/employee/projects/:projectId/documents',
            name: 'employeeProjectDocuments',
            builder: (context, state) => ProjectDocumentsScreen(
              projectId: state.pathParameters['projectId']!,
              projectName: state.uri.queryParameters['projectName'] ?? '',
            ),
          ),
          GoRoute(
            path: '/employee/leave',
            builder: (context, state) => LeaveScreen(
              targetId: state.uri.queryParameters['targetId'],
            ),
          ),
          GoRoute(
            path: '/employee/salary',
            builder: (context, state) => const SalaryScreen(),
          ),
          GoRoute(
            path: '/employee/notifications',
            builder: (context, state) => const EmployeeNotificationsScreen(),
          ),

          GoRoute(
            path: '/employee/support',
            builder: (context, state) {
              final initialChatUserId =
                  state.uri.queryParameters['initialChatUserId'];
              return SupportScreen(initialChatUserId: initialChatUserId);
            },
          ),
          GoRoute(
            path: '/employee/profile',
            builder: (context, state) =>
                const ProfilePage(userRole: 'Employee'),
          ),
        ],
      ),
    ],
  );
});
