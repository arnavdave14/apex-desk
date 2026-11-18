import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' as modern;
import '../services/employee_service.dart';

class EmployeeModel {
  final String id;
  final String employeeId;
  final String name;
  final String email;
  final String phone;
  final String role;
  final String designation;
  final String department;
  final String status;
  final String passwordStatus;
  final DateTime joinDate;
  final double salary;
  final String? avatarId;
  final String? dob;
  final String? about;
  final String? profileImageUrl;
  final List<String> skills;
  final String? socialLinkedin;
  final String? socialGithub;
  final String? socialInstagram;
  final bool isClockedIn;
  final double? attendancePercentage;
  final double? presentDays;
  final int? totalWorkingDays;
  final double targetHours;

  EmployeeModel({
    required this.id,
    required this.employeeId,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    required this.designation,
    required this.department,
    required this.status,
    required this.passwordStatus,
    required this.joinDate,
    required this.salary,
    this.avatarId,
    this.dob,
    this.about,
    this.profileImageUrl,
    this.skills = const [],
    this.socialLinkedin,
    this.socialGithub,
    this.socialInstagram,
    this.isClockedIn = false,
    this.attendancePercentage,
    this.presentDays,
    this.totalWorkingDays,
    this.targetHours = 8.0,
  });

  factory EmployeeModel.fromApi(Map<String, dynamic> data) {
    List<String> parsedSkills = [];
    if (data['skills'] != null) {
      if (data['skills'] is List) {
        parsedSkills = (data['skills'] as List).map((e) => e.toString()).toList();
      } else if (data['skills'] is String && (data['skills'] as String).isNotEmpty) {
        parsedSkills = (data['skills'] as String).split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      }
    }
    return EmployeeModel(
      id: data['id'].toString(), // API returns int id
      employeeId: data['employee_id'] as String? ?? '',
      name: data['name'] as String? ?? '',
      email: data['email'] as String? ?? '',
      phone: data['phone'] as String? ?? '',
      role: data['role'] as String? ?? 'EMPLOYEE',
      designation: data['designation'] as String? ?? '',
      department: data['department'] as String? ?? '',
      status: data['status'] as String? ?? 'Active',
      passwordStatus: data['password_status'] as String? ?? 'SET',
      joinDate: (data['joining_date'] != null)
          ? DateTime.tryParse(data['joining_date']) ?? DateTime.now()
          : (data['created_at'] != null
              ? DateTime.tryParse(data['created_at']) ?? DateTime.now()
              : (data['joinDate'] != null
                  ? DateTime.tryParse(data['joinDate']) ?? DateTime.now()
                  : DateTime.now())),
      salary: (data['salary'] as num?)?.toDouble() ?? 0.0,
      avatarId: data['avatar_id'] as String?,
      dob: data['dob'] ?? data['date_of_birth'] ?? data['dateOfBirth'],
      about: data['about'] as String?,
      profileImageUrl: data['profile_image_url'] ?? data['profileImageUrl'],
      skills: parsedSkills,
      socialLinkedin: data['social_linkedin'] ?? data['socialLinkedin'],
      socialGithub: data['social_github'] ?? data['socialGithub'],
      socialInstagram: data['social_instagram'] ?? data['socialInstagram'],
      isClockedIn: data['is_clocked_in'] == true,
      attendancePercentage: (data['attendance_percentage'] as num?)?.toDouble(),
      presentDays: (data['present_days'] as num?)?.toDouble() ?? 0.0,
      totalWorkingDays: (data['total_working_days'] as num?)?.toInt() ?? 0,
      targetHours: (data['target_hours'] as num?)?.toDouble() ?? 8.0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'employee_id': employeeId,
      'name': name,
      'email': email,
      'phone': phone,
      'role': role,
      'designation': designation,
      'department': department,
      'status': status,
      'password_status': passwordStatus,
      'joinDate': joinDate.toIso8601String(),
      'salary': salary,
      'avatar_id': avatarId,
      'password': 'password123',
      'target_hours': targetHours,
    };
  }
}

final employeeServiceProvider = modern.Provider<EmployeeService>((ref) {
  return EmployeeService();
});

final employeesProvider =
    StateNotifierProvider<EmployeesNotifier, List<EmployeeModel>>((ref) {
      return EmployeesNotifier(EmployeeService());
    });

class EmployeesNotifier extends StateNotifier<List<EmployeeModel>> {
  final EmployeeService _employeeService;

  EmployeesNotifier(this._employeeService) : super([]) {
    _loadFromApi();
  }

  Future<void> _loadFromApi() async {
    try {
      final employees = await _employeeService.getEmployees();
      state = employees;
    } catch (e) {
      debugPrint("Failed to load employees from API: $e");
      state = [];
    }
  }

  Future<void> refresh() => _loadFromApi();

  Future<void> addEmployee(EmployeeModel emp) async {
    try {
      final Map<String, dynamic> employeeData = {
        'name': emp.name,
        'email': emp.email,
        'role': emp.role.toUpperCase(),
        'department': emp.department,
        'designation': emp.designation,
        'phone': emp.phone,
        'salary': emp.salary,
        'joining_date': emp.joinDate.toIso8601String().split('T').first,
        'status': emp.status,
        'avatar_id': emp.avatarId,
        'target_hours': emp.targetHours,
      };
      
      final createdEmp = await _employeeService.createEmployee(employeeData);
      state = [...state, createdEmp];
    } catch (e) {
      debugPrint("Failed to add employee via API: $e");
      rethrow;
    }
  }

  Future<void> updateEmployee(EmployeeModel emp, {String? password}) async {
    try {
      final Map<String, dynamic> employeeData = {
        'name': emp.name,
        'email': emp.email,
        'employee_id': emp.employeeId,
        'role': emp.role.toUpperCase(),
        'department': emp.department,
        'designation': emp.designation,
        'phone': emp.phone,
        'salary': emp.salary,
        'joining_date': emp.joinDate.toIso8601String().split('T').first,
        'status': emp.status,
        'avatar_id': emp.avatarId,
        'target_hours': emp.targetHours,
      };

      if (password != null && password.trim().isNotEmpty) {
        employeeData['password'] = password.trim();
      }

      final updatedEmp = await _employeeService.updateEmployee(emp.id, employeeData);
      state = state.map((e) => e.id == updatedEmp.id ? updatedEmp : e).toList();
    } catch (e) {
      debugPrint("Failed to update employee via API: $e");
      rethrow;
    }
  }

  Future<void> deleteEmployee(String id) async {
    try {
      await _employeeService.deleteEmployee(id);
      state = state.where((e) => e.id != id).toList();
    } catch (e) {
      debugPrint("Failed to delete employee via API: $e");
      rethrow;
    }
  }
}
