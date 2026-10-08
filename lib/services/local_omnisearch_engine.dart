import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../providers/projects_provider.dart';
import '../providers/employees_provider.dart';
import '../providers/inquiry_provider.dart';
import '../providers/today_tasks_provider.dart';
import '../providers/leave_provider.dart';
import '../providers/payment_ledger_provider.dart';
import '../providers/auth_provider.dart';

class LocalOmnisearchEngine {
  static List<Map<String, dynamic>> search({
    required WidgetRef ref,
    required String query,
    required bool isAdmin,
  }) {
    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) return [];

    final tokens = trimmed.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    if (tokens.isEmpty) return [];

    bool matches(List<String?> fields) {
      for (final token in tokens) {
        bool tokenFound = false;
        for (final field in fields) {
          if (field != null && field.toLowerCase().contains(token)) {
            tokenFound = true;
            break;
          }
        }
        if (!tokenFound) return false;
      }
      return true;
    }

    final results = <Map<String, dynamic>>[];

    // 1. Projects (Admin sees all; Employee sees their projects)
    try {
      final projects = isAdmin
          ? ref.read(projectsProvider)
          : ref.read(employeeProjectsProvider);

      for (final p in projects) {
        if (matches([p.projectName, p.clientName, p.companyName, p.status, p.description])) {
          final id = p.id;
          final client = p.clientName.isNotEmpty ? 'Client: ${p.clientName}' : '';
          final status = p.status.isNotEmpty ? 'Status: ${p.status}' : '';
          final company = p.companyName.isNotEmpty ? p.companyName : '';
          final sub = [
            if (company.isNotEmpty) company,
            if (client.isNotEmpty) client,
            if (status.isNotEmpty) status,
            'Click to view project details',
          ].join(' • ');

          results.add({
            'title': p.projectName,
            'subtitle': sub,
            'icon': LucideIcons.folder,
            'route': isAdmin
                ? (id.isNotEmpty ? '/admin/projects/$id' : '/admin/projects')
                : (id.isNotEmpty ? '/employee/projects/$id' : '/employee/projects'),
            'category': 'PROJECTS',
            'score': 85,
            'metadata': {'id': id, 'name': p.projectName},
          });
        }
      }
    } catch (_) {}

    // 2. Employees (Admin: Company staff; Employee: Teammates)
    try {
      final employees = ref.read(employeesProvider);
      final currentUser = ref.read(currentUserProvider).asData?.value;
      final currentEmpId = currentUser?.employeeId ?? '';

      for (final emp in employees) {
        if (matches([
          emp.name,
          emp.designation,
          emp.department,
          emp.employeeId,
          emp.email,
          emp.phone,
          emp.role,
        ])) {
          final id = emp.id;
          final desig = emp.designation.isNotEmpty ? emp.designation : emp.role;
          final dept = emp.department;
          final empId = emp.employeeId.isNotEmpty ? 'ID: ${emp.employeeId}' : '';
          final isSelf = currentEmpId.isNotEmpty && emp.employeeId == currentEmpId;

          final sub = [
            if (desig.isNotEmpty) desig,
            if (dept.isNotEmpty) dept,
            if (empId.isNotEmpty) empId,
            if (emp.phone.isNotEmpty) emp.phone,
            isAdmin
                ? 'Click to view profile'
                : (isSelf ? 'Your Profile' : 'Teammate • Click to view details'),
          ].join(' • ');

          results.add({
            'title': emp.name,
            'subtitle': sub,
            'icon': LucideIcons.user,
            'route': isAdmin
                ? (id.isNotEmpty ? '/admin/employees?targetId=$id' : '/admin/employees')
                : (isSelf ? '/employee/profile' : 'employee_modal:$id'),
            'category': 'EMPLOYEES',
            'score': 90,
            'metadata': {'id': id, 'name': emp.name, 'employeeId': emp.employeeId, 'employee': emp},
          });
        }
      }
    } catch (_) {}

    // 3. Leads & CRM (Admin: All Leads; Employee: Assigned Leads)
    try {
      final leadsState = ref.read(leadsProvider);
      final currentUser = ref.read(currentUserProvider).asData?.value;
      final currentEmpId = currentUser?.employeeId ?? '';
      final currentName = currentUser?.name ?? '';

      for (final lead in leadsState.leads) {
        // If employee, only include leads assigned to them or created by them
        if (!isAdmin) {
          final assignedId = lead.assignedEmployeeId ?? '';
          final assignedName = lead.assignedEmployeeName ?? '';
          final createdBy = lead.createdBy ?? '';
          final isAssigned = (currentEmpId.isNotEmpty && assignedId == currentEmpId) ||
              (currentName.isNotEmpty && assignedName.toLowerCase() == currentName.toLowerCase()) ||
              (currentEmpId.isNotEmpty && createdBy == currentEmpId);
          if (!isAssigned) continue;
        }

        if (matches([
          lead.clientName,
          lead.companyName,
          lead.projectName,
          lead.clientPhone,
          lead.clientEmail,
          lead.status,
          lead.temperature,
          lead.priority,
        ])) {
          final id = lead.id;
          final company = lead.companyName;
          final project = lead.projectName;
          final phone = lead.clientPhone;
          final status = lead.status.isNotEmpty ? 'Status: ${lead.status}' : '';
          final sub = [
            if (company.isNotEmpty) company,
            if (project.isNotEmpty) project,
            if (phone.isNotEmpty) phone,
            if (status.isNotEmpty) status,
            'Click to view lead',
          ].join(' • ');

          results.add({
            'title': lead.clientName,
            'subtitle': sub,
            'icon': LucideIcons.userCheck,
            'route': isAdmin
                ? (id.isNotEmpty ? '/admin/leads?targetId=$id' : '/admin/leads')
                : (id.isNotEmpty ? '/employee/leads?targetId=$id' : '/employee/leads'),
            'category': 'LEADS',
            'score': 75,
            'metadata': {'id': id, 'clientName': lead.clientName},
          });
        }
      }
    } catch (_) {}

    // 4. Tasks (Admin & Employee)
    try {
      final tasks = ref.read(todayTasksProvider);
      for (final t in tasks) {
        if (matches([
          t.title,
          t.description,
          t.assignedEmployeeName,
          t.status,
          t.priority,
        ])) {
          final sub = [
            'Status: ${t.status}',
            'Priority: ${t.priority}',
            if (t.assignedEmployeeName.isNotEmpty) 'Assigned: ${t.assignedEmployeeName}',
            'Click to open tasks',
          ].join(' • ');

          results.add({
            'title': t.title,
            'subtitle': sub,
            'icon': LucideIcons.checkSquare,
            'route': isAdmin ? '/admin/tasks' : '/employee/tasks',
            'category': 'TASKS',
            'score': 80,
            'metadata': {'id': t.id, 'title': t.title},
          });
        }
      }
    } catch (_) {}

    // 5. Leave Requests
    try {
      final leavesAsync = isAdmin
          ? ref.read(adminLeavesProvider)
          : ref.read(employeeLeavesProvider);

      final leaves = leavesAsync.asData?.value ?? [];
      for (final l in leaves) {
        if (matches([
          l.employeeName,
          l.leaveType,
          l.status,
          l.reason,
        ])) {
          final id = l.id.toString();
          final title = l.employeeName.isNotEmpty
              ? '${l.employeeName}: ${l.leaveType}'
              : l.leaveType;
          final sub = 'Status: ${l.status} • ${l.totalDays} day(s) • Click to view request';

          results.add({
            'title': title,
            'subtitle': sub,
            'icon': LucideIcons.calendarOff,
            'route': isAdmin
                ? (id.isNotEmpty ? '/admin/leave-requests?targetId=$id' : '/admin/leave-requests')
                : (id.isNotEmpty ? '/employee/leave?targetId=$id' : '/employee/leave'),
            'category': 'LEAVES',
            'score': 70,
            'metadata': {'id': id},
          });
        }
      }
    } catch (_) {}

    // 6. Payments & Khata Parties (Admin only)
    if (isAdmin) {
      try {
        final khataState = ref.read(paymentKhataProvider);
        for (final p in khataState.parties) {
          if (matches([p.name, p.companyName, p.phone, p.email, p.partyType])) {
            final id = p.id.toString();
            final company = p.companyName ?? '';
            final phone = p.phone ?? '';
            final type = p.partyType.isNotEmpty ? 'Type: ${p.partyType}' : '';
            final sub = [
              if (company.isNotEmpty) company,
              if (phone.isNotEmpty) phone,
              if (type.isNotEmpty) type,
              'Click to view ledger',
            ].join(' • ');

            results.add({
              'title': p.name,
              'subtitle': sub,
              'icon': LucideIcons.creditCard,
              'route': id.isNotEmpty ? '/admin/payments?targetId=$id' : '/admin/payments',
              'category': 'PAYMENTS & CLIENTS',
              'score': 65,
              'metadata': {'id': id, 'name': p.name},
            });
          }
        }
      } catch (_) {}
    }

    return results;
  }
}
