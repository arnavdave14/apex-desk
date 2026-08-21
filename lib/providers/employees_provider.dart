import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' as modern;
import '../services/employee_service.dart';
import '../mock/demo_employees.dart';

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
  });

  factory EmployeeModel.fromApi(Map<String, dynamic> data) {
    return EmployeeModel(
      id: data['id'].toString(), // API returns int id
      employeeId: data['employee_id'] as String? ?? '',
      name: data['name'] as String,
      email: data['email'] as String,
      phone: data['phone'] as String? ?? '',
      role: data['role'] as String? ?? 'EMPLOYEE',
      designation: data['designation'] as String? ?? '',
      department: data['department'] as String? ?? 'General',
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
    };
  }
}

final employeeServiceProvider = modern.Provider<EmployeeService>((ref) {
  return EmployeeService();
});

final employeesProvider =
    StateNotifierProvider<EmployeesNotifier, List<EmployeeModel>>((ref) {
      // Create a temporary modern ProviderContainer to read modern providers in legacy StateNotifier
      // Or simply instantiate it directly here since EmployeeService has no dependencies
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
      if (employees.isNotEmpty) {
        state = employees;
      } else {
        state = DemoEmployeeData.employees;
      }
    } catch (e) {
      print("Failed to load employees from API: $e");
      state = DemoEmployeeData.employees;
    }
  }

  Future<void> refresh() => _loadFromApi();

  Future<void> addEmployee(EmployeeModel emp) async {
    try {
      // In a real scenario you would map EmployeeModel to JSON map expected by API
      final Map<String, dynamic> employeeData = {
        'name': emp.name,
        'email': emp.email,
        'role': emp.role.toUpperCase(), // Backend expects ADMIN or EMPLOYEE
        'department': emp.department,
        'phone': emp.phone,
        'salary': emp.salary,
        'status': emp.status,
        'avatar_id': emp.avatarId,
      };
      
      final createdEmp = await _employeeService.createEmployee(employeeData);
      state = [...state, createdEmp];
    } catch (e) {
      print("Failed to add employee via API: $e");
      rethrow;
    }
  }

  Future<void> updateEmployee(EmployeeModel emp) async {
    try {
      final Map<String, dynamic> employeeData = {
        'name': emp.name,
        'email': emp.email,
        'role': emp.role.toUpperCase(),
        'department': emp.department,
        'phone': emp.phone,
        'salary': emp.salary,
        'status': emp.status,
        'avatar_id': emp.avatarId,
      };

      final updatedEmp = await _employeeService.updateEmployee(emp.id, employeeData);
      state = state.map((e) => e.id == updatedEmp.id ? updatedEmp : e).toList();
    } catch (e) {
      print("Failed to update employee via API: $e");
      rethrow;
    }
  }

  Future<void> deleteEmployee(String id) async {
    try {
      await _employeeService.deleteEmployee(id);
      state = state.where((e) => e.id != id).toList();
    } catch (e) {
      print("Failed to delete employee via API: $e");
      rethrow;
    }
  }
}
