import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';
import 'auth_service.dart';

class SearchResultItem {
  final String title;
  final String subtitle;
  final dynamic icon;
  final String route;
  final String category;
  final int score;
  final Map<String, dynamic>? metadata;

  const SearchResultItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.route,
    required this.category,
    this.score = 50,
    this.metadata,
  });

  Map<String, dynamic> toMap() => {
        'title': title,
        'subtitle': subtitle,
        'icon': icon,
        'route': route,
        'category': category,
        'score': score,
        if (metadata != null) 'metadata': metadata,
      };
}

class SearchService {
  static final SearchService _instance = SearchService._internal();
  factory SearchService() => _instance;
  SearchService._internal();

  Future<String?> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('jwt_token');
    if (token == null || token.isEmpty) {
      final authService = AuthService();
      await authService.autoAuthenticateDevSession();
      token = prefs.getString('jwt_token');
    }
    return token;
  }

  /// Queries the unified backend search endpoint and returns categorized results.
  Future<List<Map<String, dynamic>>> search(
    String query, {
    required bool isAdmin,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return [];

    try {
      final token = await _getToken();
      final uri = Uri.parse(
        '${ApiConfig.baseUrl}/core/search?q=${Uri.encodeComponent(q)}',
      );

      final response = await http.get(
        uri,
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 5));

      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        final results = <Map<String, dynamic>>[];

        // 1. Employees
        final employees = (data['employees'] as List? ?? []);
        for (final item in employees) {
          final id = item['id']?.toString() ?? '';
          final name = item['name'] ?? '';
          final desig = item['designation'] ?? '';
          final dept = item['department'] ?? '';
          final empId = item['employee_id'] ?? '';
          final phone = item['phone'] ?? '';
          final email = item['email'] ?? '';
          final sub = [
            if (desig.isNotEmpty) desig,
            if (dept.isNotEmpty) dept,
            if (empId.isNotEmpty) 'ID: $empId',
            if (phone.isNotEmpty) phone,
            if (email.isNotEmpty) email,
            isAdmin ? 'Click to view profile' : 'Teammate • Click to view details',
          ].join(' • ');

          results.add({
            'title': name,
            'subtitle': sub.isNotEmpty ? sub : 'Employee',
            'icon': LucideIcons.user,
            'route': isAdmin
                ? (id.isNotEmpty ? '/admin/employees?targetId=$id' : '/admin/employees')
                : 'employee_modal:$id',
            'category': 'EMPLOYEES',
            'score': 85,
            'metadata': item,
          });
        }

        // 2. Tasks
        final tasks = (data['tasks'] as List? ?? []);
        for (final item in tasks) {
          final title = item['title'] ?? 'Untitled Task';
          final status = item['status'] ?? 'Pending';
          final priority = item['priority'] ?? 'Medium';
          final assigned = item['assigned_employee_name'] ?? '';
          final sub = [
            'Status: $status',
            'Priority: $priority',
            if (assigned.isNotEmpty) 'Assigned: $assigned',
            'Click to open tasks',
          ].join(' • ');

          results.add({
            'title': title,
            'subtitle': sub,
            'icon': LucideIcons.checkSquare,
            'route': isAdmin ? '/admin/tasks' : '/employee/tasks',
            'category': 'TASKS',
            'score': 80,
            'metadata': item,
          });
        }

        // 3. Projects
        final projects = (data['projects'] as List? ?? []);
        for (final item in projects) {
          final id = item['id']?.toString() ?? '';
          final title = item['title'] ?? 'Untitled Project';
          final code = item['project_code'] ?? '';
          final status = item['status'] ?? 'In Progress';
          final client = item['client_name'] ?? '';
          final sub = [
            if (code.isNotEmpty) 'Code: $code',
            'Status: $status',
            if (client.isNotEmpty) 'Client: $client',
            'Click to view project details',
          ].join(' • ');

          results.add({
            'title': title,
            'subtitle': sub,
            'icon': LucideIcons.folder,
            'route': isAdmin
                ? (id.isNotEmpty ? '/admin/projects/$id' : '/admin/projects')
                : (id.isNotEmpty ? '/employee/projects/$id' : '/employee/projects'),
            'category': 'PROJECTS',
            'score': 75,
            'metadata': item,
          });
        }

        // 4. Documents & Files (with OCR snippet if available)
        final documents = (data['documents'] as List? ?? []);
        for (final item in documents) {
          final title = item['title'] ?? '';
          final filename = item['original_filename'] ?? '';
          final snippet = item['snippet'] ?? '';
          final uploadedBy = item['uploaded_by_name'] ?? '';
          final projId = item['project_id']?.toString();
          final displayTitle = title.isNotEmpty ? title : filename;

          final sub = snippet.isNotEmpty
              ? 'Match: "$snippet" • Click to open'
              : [
                  if (filename.isNotEmpty && filename != displayTitle)
                    'File: $filename',
                  if (uploadedBy.isNotEmpty) 'Uploaded by $uploadedBy',
                  'Click to open documents',
                ].join(' • ');

          String docRoute;
          if (isAdmin) {
            docRoute = (projId != null && projId.isNotEmpty)
                ? '/admin/projects/$projId/documents'
                : '/admin/documents';
          } else {
            docRoute = (projId != null && projId.isNotEmpty)
                ? '/employee/projects/$projId/documents'
                : '/employee/projects';
          }

          results.add({
            'title': displayTitle,
            'subtitle': sub.isNotEmpty ? sub : 'Document',
            'icon': LucideIcons.fileText,
            'route': docRoute,
            'category': 'DOCUMENTS & FILES',
            'score': 70,
            'metadata': item,
          });
        }

        // 5. Leaves
        final leaves = (data['leaves'] as List? ?? []);
        for (final item in leaves) {
          final id = item['id']?.toString() ?? '';
          final empName = item['employee_name'] ?? '';
          final leaveType = item['leave_type'] ?? 'Leave';
          final status = item['status'] ?? 'Pending';
          final days = item['total_days'] ?? 1.0;
          final title = empName.isNotEmpty ? '$empName: $leaveType' : leaveType;
          final sub = 'Status: $status • $days day(s) • Click to view request';

          results.add({
            'title': title,
            'subtitle': sub,
            'icon': LucideIcons.calendarOff,
            'route': isAdmin
                ? (id.isNotEmpty ? '/admin/leave-requests?targetId=$id' : '/admin/leave-requests')
                : (id.isNotEmpty ? '/employee/leave?targetId=$id' : '/employee/leave'),
            'category': 'LEAVES',
            'score': 65,
            'metadata': item,
          });
        }

        // 6. Leads (Available to Admin & Employee with respective scope)
        final leads = (data['leads'] as List? ?? []);
        for (final item in leads) {
          final id = item['id']?.toString() ?? '';
          final customer = item['customer_name'] ?? 'Lead';
          final company = item['company_name'] ?? '';
          final subject = item['subject'] ?? '';
          final status = item['status'] ?? 'New';
          final phone = item['phone'] ?? '';
          final sub = [
            if (company.isNotEmpty) company,
            if (subject.isNotEmpty) subject,
            if (phone.isNotEmpty) phone,
            'Status: $status',
            'Click to view lead',
          ].join(' • ');

          results.add({
            'title': customer,
            'subtitle': sub,
            'icon': LucideIcons.userCheck,
            'route': isAdmin
                ? (id.isNotEmpty ? '/admin/leads?targetId=$id' : '/admin/leads')
                : (id.isNotEmpty ? '/employee/leads?targetId=$id' : '/employee/leads'),
            'category': 'LEADS',
            'score': 60,
            'metadata': item,
          });
        }

        // 7. Payments & Parties (Admin only)
        if (isAdmin) {
          final payments = (data['payments'] as List? ?? []);
          for (final item in payments) {
            final id = item['id']?.toString() ?? '';
            final name = item['name'] ?? 'Party';
            final company = item['company_name'] ?? '';
            final phone = item['phone'] ?? '';
            final partyType = item['party_type'] ?? 'CUSTOMER';
            final sub = [
              if (company.isNotEmpty) company,
              if (phone.isNotEmpty) phone,
              'Type: $partyType',
              'Click to view ledger',
            ].join(' • ');

            results.add({
              'title': name,
              'subtitle': sub,
              'icon': LucideIcons.creditCard,
              'route': id.isNotEmpty ? '/admin/payments?targetId=$id' : '/admin/payments',
              'category': 'PAYMENTS & CLIENTS',
              'score': 58,
              'metadata': item,
            });
          }
        }

        // 8. Notifications
        final notifications = (data['notifications'] as List? ?? []);
        for (final item in notifications) {
          final title = item['title'] ?? 'Notification';
          final message = item['message'] ?? '';
          results.add({
            'title': title,
            'subtitle': '$message • Click to view',
            'icon': LucideIcons.bell,
            'route':
                isAdmin ? '/admin/notifications' : '/employee/notifications',
            'category': 'NOTIFICATIONS',
            'score': 55,
            'metadata': item,
          });
        }

        return results;
      }
    } catch (e) {
      debugPrint('SearchService error: $e');
    }
    return [];
  }
}
