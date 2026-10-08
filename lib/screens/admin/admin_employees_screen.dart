import 'package:flutter/material.dart';
import '../../widgets/premium/premium_filter_dropdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_colors.dart';
import '../../widgets/premium/premium_search_field.dart';
import '../../widgets/premium/premium_data_table.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';
import '../../widgets/dialogs/add_edit_employee_dialog.dart';
import '../../providers/employees_provider.dart';

export '../../providers/employees_provider.dart';

typedef Employee = EmployeeModel;

const _avatarGradients = [
  [Color(0xFF6366F1), Color(0xFF8B5CF6)], // Indigo-Purple
  [Color(0xFF3B82F6), Color(0xFF06B6D4)], // Blue-Cyan
  [Color(0xFF10B981), Color(0xFF34D399)], // Emerald
  [Color(0xFFF59E0B), Color(0xFFF97316)], // Amber-Orange
  [Color(0xFFEF4444), Color(0xFFF97316)], // Red-Orange
  [Color(0xFF8B5CF6), Color(0xFFEC4899)], // Purple-Pink
  [Color(0xFF14B8A6), Color(0xFF22D3EE)], // Teal-Sky
  [Color(0xFFF43F5E), Color(0xFFFB923C)], // Rose-Orange
  [Color(0xFF6366F1), Color(0xFF22D3EE)], // Indigo-Cyan
  [Color(0xFF84CC16), Color(0xFF22C55E)], // Lime-Green
  [Color(0xFFA855F7), Color(0xFF3B82F6)], // Purple-Blue
  [Color(0xFFFFBA08), Color(0xFFF43F5E)], // Yellow-Rose
];

List<Color> _employeeAvatarGradient(String? avatarId, String fallbackName) {
  if (avatarId != null && avatarId.isNotEmpty) {
    final idx = int.tryParse(avatarId.replaceAll('avatar_', ''));
    if (idx != null && idx >= 1 && idx <= _avatarGradients.length) {
      return _avatarGradients[idx - 1];
    }
  }
  final hash = fallbackName.codeUnits.fold(0, (a, b) => a + b);
  return _avatarGradients[hash % _avatarGradients.length];
}

// ---------- Screen ----------
class AdminEmployeesScreen extends ConsumerStatefulWidget {
  final String? targetId;

  const AdminEmployeesScreen({super.key, this.targetId});

  @override
  ConsumerState<AdminEmployeesScreen> createState() =>
      _AdminEmployeesScreenState();
}

class _AdminEmployeesScreenState extends ConsumerState<AdminEmployeesScreen> {
  String _search = '';
  String _filterDept = 'All';
  String _filterStatus = 'All';
  bool _isGridView = true;
  String? _processedTargetId;

  final Set<String> _deletingIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(employeesProvider.notifier).refresh();
      }
    });
    _checkTargetId();
  }

  @override
  void didUpdateWidget(covariant AdminEmployeesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkTargetId();
  }

  void _checkTargetId() {
    final targetId = widget.targetId;
    if (targetId != null &&
        targetId.isNotEmpty &&
        targetId != _processedTargetId) {
      _processedTargetId = targetId;
      _search = '';
      _filterDept = 'All';
      _filterStatus = 'All';

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final employees = ref.read(employeesProvider);
        final emp = employees.firstWhere(
          (e) =>
              e.id == targetId ||
              e.employeeId.toLowerCase() == targetId.toLowerCase(),
          orElse: () => EmployeeModel(
            id: '',
            employeeId: '',
            name: '',
            email: '',
            phone: '',
            role: 'Employee',
            designation: '',
            department: '',
            status: '',
            passwordStatus: 'Set',
            joinDate: DateTime.now(),
            salary: 0.0,
          ),
        );
        if (emp.id.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Related employee record is no longer available.'),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        } else {
          context.go('/admin/employees/${emp.id}', extra: emp);
        }
      });
    }
  }

  static const _departments = [
    'All',
    'Engineering',
    'Design',
    'Sales',
    'HR',
    'Marketing',
    'Finance',
  ];
  static const _statuses = ['All', 'Active', 'On Leave', 'Inactive'];

  @override
  Widget build(BuildContext context) {
    final employees = ref.watch(employeesProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    bool isClockedIn(EmployeeModel e) {
      return e.isClockedIn;
    }

    final activeCount = employees.where((e) => isClockedIn(e)).length;
    final onLeaveCount = employees.where((e) => e.status == 'On Leave').length;
    final inactiveCount = (employees.length - activeCount - onLeaveCount).clamp(0, employees.length);

    final filtered = employees.where((e) {
      final query = _search.trim().toLowerCase();
      final matchSearch = query.isEmpty ||
          e.name.toLowerCase().contains(query) ||
          e.email.toLowerCase().contains(query) ||
          e.employeeId.toLowerCase().contains(query) ||
          e.designation.toLowerCase().contains(query) ||
          e.department.toLowerCase().contains(query);
      final matchDept = _filterDept == 'All' || e.department == _filterDept;

      bool matchStatus = true;
      if (_filterStatus == 'Active') {
        matchStatus = isClockedIn(e);
      } else if (_filterStatus == 'On Leave') {
        matchStatus = e.status == 'On Leave';
      } else if (_filterStatus == 'Inactive') {
        matchStatus = !isClockedIn(e) && e.status != 'On Leave';
      }

      return matchSearch && matchDept && matchStatus;
    }).toList();

    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ────────────────────────────────────────────────────────
          LayoutBuilder(
            builder: (context, constraints) {
              final isHeaderNarrow = constraints.maxWidth < 840;

              final chips = Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.end,
                children: [
                  _filterChip('Active', activeCount, AppColors.success, isDark),
                  _filterChip(
                      'On Leave', onLeaveCount, AppColors.warning, isDark),
                  _filterChip(
                      'Inactive', inactiveCount, AppColors.error, isDark),
                  _buildActionButton(
                    label: 'Add Employee',
                    icon: LucideIcons.userPlus,
                    isDark: isDark,
                    isPrimary: true,
                    onTap: () => _showEmployeeDialog(context),
                  ),
                ],
              );

              if (isHeaderNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Employee Management',
                      style: Theme.of(context)
                          .textTheme
                          .headlineMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Manage your team members, roles, and departments.',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondaryLight,
                          ),
                    ),
                    const SizedBox(height: 12),
                    chips,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Employee Management',
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Manage your team members, roles, and departments.',
                          style:
                              Theme.of(context).textTheme.bodyLarge?.copyWith(
                                    color: isDark
                                        ? AppColors.textSecondaryDark
                                        : AppColors.textSecondaryLight,
                                  ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  chips,
                ],
              );
            },
          ),
          const SizedBox(height: 20),

          // ── Search & Filter Control Row ───────────────────────────────────
          Builder(
            builder: (context) {
              final isNarrow = MediaQuery.of(context).size.width < 780;

              if (isNarrow) {
                return Column(
                  children: [
                    PremiumSearchField(
                      hintText: 'Search employees...',
                      isDark: isDark,
                      height: 38,
                      borderRadius: 999,
                      onChanged: (v) => setState(() => _search = v),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: PremiumFilterDropdown<String>(
                            hint: 'Department',
                            value: _filterDept,
                            items: _departments,
                            itemLabelBuilder: (v) => v,
                            onChanged: (v) => setState(() => _filterDept = v!),
                            isDark: isDark,
                            height: 38,
                            borderRadius: 999,
                            prefixIcon: LucideIcons.building2,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: PremiumFilterDropdown<String>(
                            hint: 'Status',
                            value: _filterStatus,
                            items: _statuses,
                            itemLabelBuilder: (v) => v,
                            onChanged: (v) =>
                                setState(() => _filterStatus = v!),
                            isDark: isDark,
                            height: 38,
                            borderRadius: 999,
                            prefixIcon: LucideIcons.filter,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _buildSegmentedViewToggle(isDark),
                      ],
                    ),
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Search field — flexible & wider
                  Expanded(
                    flex: 1,
                    child: PremiumSearchField(
                      hintText: 'Search employees...',
                      isDark: isDark,
                      height: 38,
                      borderRadius: 999,
                      onChanged: (v) => setState(() => _search = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Department Dropdown
                  SizedBox(
                    width: 155,
                    child: PremiumFilterDropdown<String>(
                      hint: 'Department',
                      value: _filterDept,
                      items: _departments,
                      itemLabelBuilder: (v) => v,
                      onChanged: (v) => setState(() => _filterDept = v!),
                      isDark: isDark,
                      height: 38,
                      borderRadius: 999,
                      prefixIcon: LucideIcons.building2,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Status Dropdown
                  SizedBox(
                    width: 125,
                    child: PremiumFilterDropdown<String>(
                      hint: 'Status',
                      value: _filterStatus,
                      items: _statuses,
                      itemLabelBuilder: (v) => v,
                      onChanged: (v) => setState(() => _filterStatus = v!),
                      isDark: isDark,
                      height: 38,
                      borderRadius: 999,
                      prefixIcon: LucideIcons.filter,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Grid / List Segmented Toggle
                  _buildSegmentedViewToggle(isDark),
                ],
              );
            },
          ),
          const SizedBox(height: 12),

          // ── Employees Grid / Table with Smooth Transition ─────────────────
          Expanded(
            child: filtered.isEmpty
                ? _buildEmpty(isDark)
                : _isGridView
                    ? _buildGrid(filtered, isDark, isClockedIn)
                    : _buildTable(filtered, isDark, isClockedIn),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required bool isDark,
    required VoidCallback onTap,
    bool isPrimary = false,
  }) {
    final primaryColor = const Color(0xFF6366F1);
    final bgColor = primaryColor.withValues(alpha: isDark ? 0.08 : 0.05);
    final borderColor = primaryColor.withValues(alpha: isDark ? 0.25 : 0.18);
    final textColor = primaryColor;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: 35,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: borderColor, width: 1.0),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: textColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: textColor,
                  fontWeight: isPrimary ? FontWeight.w700 : FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Interactive Filter Chip ───────────────────────────────────────────────
  Widget _filterChip(String label, int value, Color color, bool isDark) {
    final isSelected = _filterStatus == label;

    final bgColor = isSelected
        ? color.withValues(alpha: isDark ? 0.12 : 0.04)
        : color.withValues(alpha: isDark ? 0.05 : 0.02);

    final borderColor = isSelected
        ? color.withValues(alpha: isDark ? 0.55 : 0.38)
        : color.withValues(alpha: isDark ? 0.18 : 0.12);

    final textColor = isSelected
        ? (isDark ? Colors.white : color)
        : (isDark ? color.withValues(alpha: 0.95) : color);

    final dotColor = color;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          setState(() {
            _filterStatus = isSelected ? 'All' : label;
          });
        },
        borderRadius: BorderRadius.circular(18),
        mouseCursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: 35,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(18),
            border:
                Border.all(color: borderColor, width: 1.0),
            boxShadow: [
              if (isSelected)
                BoxShadow(
                  color: color.withValues(alpha: 0.05),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$label: ',
                style: TextStyle(
                  color: textColor,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  fontSize: 12.0,
                  height: 1.15,
                  leadingDistribution: TextLeadingDistribution.even,
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, anim) =>
                    ScaleTransition(scale: anim, child: child),
                child: Text(
                  '$value',
                  key: ValueKey('stat_${label}_$value'),
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12.0,
                    height: 1.15,
                    leadingDistribution: TextLeadingDistribution.even,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Compact Segmented View Toggle (Grid / List) ───────────────────────────
  Widget _buildSegmentedViewToggle(bool isDark) {
    final bgColor = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    return Container(
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildSegmentButton(
            label: 'Grid',
            icon: LucideIcons.layoutGrid,
            isSelected: _isGridView,
            onTap: () => setState(() => _isGridView = true),
            isDark: isDark,
          ),
          const SizedBox(width: 3),
          _buildSegmentButton(
            label: 'List',
            icon: LucideIcons.list,
            isSelected: !_isGridView,
            onTap: () => setState(() => _isGridView = false),
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentButton({
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final activeBgColor = primaryColor.withValues(alpha: isDark ? 0.12 : 0.04);
    final activeBorderColor = primaryColor.withValues(alpha: isDark ? 0.55 : 0.38);
    final activeTextColor = isDark ? Colors.white : primaryColor;
    final inactiveTextColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
          decoration: BoxDecoration(
            color: isSelected ? activeBgColor : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: isSelected
                ? Border.all(color: activeBorderColor, width: 1.0)
                : null,
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: primaryColor.withValues(alpha: 0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: isSelected ? activeTextColor : inactiveTextColor,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected ? activeTextColor : inactiveTextColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Employee Grid View ────────────────────────────────────────────────────
  Widget _buildGrid(
      List<Employee> list, bool isDark, bool Function(EmployeeModel) isClockedIn) {
    return GridView.builder(
      key: const ValueKey('grid_view'),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 380,
        mainAxisExtent: 290,
        crossAxisSpacing: 18,
        mainAxisSpacing: 18,
      ),
      itemCount: list.length,
      itemBuilder: (ctx, i) {
        final emp = list[i];
        return _AnimatedEmployeeCard(
          key: ValueKey('emp_card_${emp.id}'),
          emp: emp,
          index: i,
          isDark: isDark,
          isClockedIn: isClockedIn(emp),
          isDeleting: _deletingIds.contains(emp.id),
          onTap: () => context.push('/admin/employees/${emp.id}', extra: emp),
          onDelete: () => _confirmDelete(context, emp),
        );
      },
    );
  }

  // ── Employee Table View ───────────────────────────────────────────────────
  Widget _buildTable(
      List<Employee> list, bool isDark, bool Function(EmployeeModel) isClockedIn) {
    final currencyFormat = NumberFormat.currency(symbol: '₹', decimalDigits: 0);

    return PremiumDataTable(
      key: const ValueKey('table_view'),
      isDark: isDark,
      columnFlexes: const [3, 2, 2, 3, 2, 2, 1],
      minWidth: 950.0,
      columns: const [
        DataColumn(
          label:
              Text('Employee', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        DataColumn(
          label: Text('Designation',
              style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        DataColumn(
          label:
              Text('Department', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        DataColumn(
          label: Text('Contact', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        DataColumn(
          label: Text('Status', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        DataColumn(
          label: Text('Salary', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        DataColumn(
          label: Text('Actions', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      ],
      rows: list.map((emp) {
        final clockedIn = isClockedIn(emp);
        final statusText = emp.status == 'On Leave'
            ? 'On Leave'
            : (clockedIn ? 'Active' : 'Inactive');

        final statusColor = statusText == 'Active'
            ? AppColors.success
            : statusText == 'On Leave'
                ? AppColors.warning
                : AppColors.error;

        final isDeleting = _deletingIds.contains(emp.id);

        return DataRow(
          key: ValueKey(emp.id),
          onSelectChanged: (_) =>
              context.push('/admin/employees/${emp.id}', extra: emp),
          cells: [
            DataCell(
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: _employeeAvatarGradient(emp.avatarId, emp.name),
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Text(
                      emp.name.isNotEmpty ? emp.name[0].toUpperCase() : '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          emp.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          emp.employeeId.isNotEmpty
                              ? emp.employeeId
                              : 'EMP-${emp.id}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondaryLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            DataCell(
              Text(
                emp.designation.isNotEmpty ? emp.designation : emp.role,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            DataCell(
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  emp.department,
                  style: const TextStyle(
                    color: Color(0xFF6366F1),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            DataCell(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    emp.email,
                    style: const TextStyle(fontSize: 12.5),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (emp.phone.isNotEmpty)
                    Text(
                      emp.phone,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                    ),
                ],
              ),
            ),
            DataCell(
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusText,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            DataCell(
              Text(
                currencyFormat.format(emp.salary),
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            DataCell(
              isDeleting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(LucideIcons.edit2, size: 15),
                          color: const Color(0xFF3B82F6),
                          tooltip: 'Edit Employee',
                          onPressed: () => _showEmployeeDialog(context, emp),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.trash2, size: 15),
                          color: AppColors.error,
                          tooltip: 'Delete Employee',
                          onPressed: () => _confirmDelete(context, emp),
                        ),
                      ],
                    ),
            ),
          ],
        );
      }).toList(),
    );
  }

  // ── Clean Animated Empty State ────────────────────────────────────────────
  Widget _buildEmpty(bool isDark) {
    return Center(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        builder: (context, val, child) => Opacity(
          opacity: val,
          child: Transform.scale(
            scale: 0.95 + (0.05 * val),
            child: child,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color:
                    isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
              ),
              child: Icon(
                LucideIcons.users,
                size: 48,
                color:
                    isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'No employees found',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color:
                    isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Try changing your search or filters.',
              style: TextStyle(
                fontSize: 13.5,
                color:
                    isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Real PostgreSQL Delete Confirmation Dialog ────────────────────────────
  void _confirmDelete(BuildContext context, Employee emp) async {
    final confirmed = await showDeleteConfirmationDialog(
      context,
      title: 'Delete Employee?',
      message:
          'Are you sure you want to permanently delete ${emp.name} (${emp.employeeId.isNotEmpty ? emp.employeeId : 'EMP-${emp.id}'})?\n\nThis action will remove the employee and their associated records from PostgreSQL.',
    );

    if (confirmed == true && context.mounted) {
      setState(() => _deletingIds.add(emp.id));
      final messenger = ScaffoldMessenger.of(context);

      try {
        await ref.read(employeesProvider.notifier).deleteEmployee(emp.id);
        if (mounted) {
          messenger.showSnackBar(
            SnackBar(
              content: Text('Employee ${emp.name} deleted successfully.'),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                'Failed to delete employee: ${e.toString().replaceAll('Exception: ', '')}',
              ),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } finally {
        if (mounted) {
          setState(() => _deletingIds.remove(emp.id));
        }
      }
    }
  }

  // ── Add / Edit Employee Dialog ────────────────────────────────────────────
  void _showEmployeeDialog(BuildContext context, [Employee? existing]) {
    showAddEditEmployeeDialog(context, existing: existing);
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  ANIMATED EMPLOYEE CARD WIDGET (Approved SaaS Design & Micro-Animations)
// ══════════════════════════════════════════════════════════════════════════════

class _AnimatedEmployeeCard extends StatefulWidget {
  final Employee emp;
  final int index;
  final bool isDark;
  final bool isClockedIn;
  final bool isDeleting;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _AnimatedEmployeeCard({
    super.key,
    required this.emp,
    required this.index,
    required this.isDark,
    required this.isClockedIn,
    required this.isDeleting,
    required this.onTap,
    required this.onDelete,
  });

  @override
  State<_AnimatedEmployeeCard> createState() => _AnimatedEmployeeCardState();
}

class _AnimatedEmployeeCardState extends State<_AnimatedEmployeeCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final emp = widget.emp;
    final isDark = widget.isDark;

    final effectiveStatus = emp.status == 'On Leave'
        ? 'On Leave'
        : (widget.isClockedIn ? 'Active' : 'Inactive');

    final statusColor = effectiveStatus == 'Active'
        ? AppColors.success
        : effectiveStatus == 'On Leave'
            ? AppColors.warning
            : AppColors.error;

    final colors = _employeeAvatarGradient(emp.avatarId, emp.name);

    final currencyFormat = NumberFormat.currency(symbol: '₹', decimalDigits: 0);
    final joinDateStr = DateFormat('MMM dd, yyyy').format(emp.joinDate);

    // Staggered entrance animation
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 250 + (widget.index * 40).clamp(0, 300)),
      curve: Curves.easeOutCubic,
      builder: (context, progress, child) {
        return Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(0, 15 * (1 - progress)),
            child: child,
          ),
        );
      },
      child: MouseRegion(
        onEnter: (_) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _isHovered = true);
          });
        },
        onExit: (_) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _isHovered = false);
          });
        },
        cursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, _isHovered ? -3.0 : 0.0, 0),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _isHovered
                  ? const Color(0xFF6366F1).withValues(alpha: 0.45)
                  : (isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFE2E8F0)),
              width: _isHovered ? 1.5 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: _isHovered
                    ? const Color(0xFF6366F1).withValues(alpha: 0.12)
                    : (isDark
                        ? Colors.black.withValues(alpha: 0.25)
                        : Colors.black.withValues(alpha: 0.04)),
                blurRadius: _isHovered ? 16 : 8,
                offset: Offset(0, _isHovered ? 6 : 2),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Top Header Row (Avatar + Name/ID + Status Badge + Delete)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Avatar with subtle scale on hover
                        AnimatedScale(
                          scale: _isHovered ? 1.05 : 1.0,
                          duration: const Duration(milliseconds: 180),
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: colors,
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: colors.first.withValues(alpha: 0.28),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Text(
                                emp.name.isNotEmpty
                                    ? emp.name
                                        .split(' ')
                                        .map((n) => n.isNotEmpty ? n[0] : '')
                                        .take(2)
                                        .join()
                                        .toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Name, ID & Department
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                emp.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14.5,
                                  color: isDark
                                      ? const Color(0xFFF1F5F9)
                                      : const Color(0xFF0F172A),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${emp.employeeId.isNotEmpty ? emp.employeeId : 'EMP-${emp.id}'} · ${emp.designation.isNotEmpty ? emp.designation : emp.role}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: isDark
                                      ? const Color(0xFF94A3B8)
                                      : const Color(0xFF64748B),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF6366F1)
                                      .withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  emp.department,
                                  style: const TextStyle(
                                    color: Color(0xFF6366F1),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Status & Action
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: statusColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    effectiveStatus,
                                    style: TextStyle(
                                      color: statusColor,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            // Quick Delete Action
                            if (widget.isDeleting)
                              const Padding(
                                padding: EdgeInsets.all(4.0),
                                child: SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            else
                              InkWell(
                                onTap: widget.onDelete,
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.all(4.0),
                                  child: Icon(
                                    LucideIcons.trash2,
                                    size: 14,
                                    color: isDark
                                        ? const Color(0xFF64748B)
                                        : const Color(0xFF94A3B8),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),

                    const Spacer(),

                    // ── Middle Meta Info (Email, Phone, Joined, Salary)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.02)
                            : Colors.black.withValues(alpha: 0.02),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _infoRow(
                                  LucideIcons.mail,
                                  emp.email,
                                  isDark,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _infoRow(
                                  LucideIcons.phone,
                                  emp.phone.isNotEmpty ? emp.phone : '--',
                                  isDark,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: _infoRow(
                                  LucideIcons.calendar,
                                  'Joined: $joinDateStr',
                                  isDark,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _infoRow(
                                  LucideIcons.wallet,
                                  currencyFormat.format(emp.salary),
                                  isDark,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const Spacer(),

                    // ── Bottom Attendance Summary Box
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Attendance (This Month)',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: isDark
                                      ? const Color(0xFF94A3B8)
                                      : const Color(0xFF64748B),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                emp.status == 'Inactive' || emp.attendancePercentage == null
                                    ? '--'
                                    : '${emp.attendancePercentage!.toStringAsFixed(0)}%',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.success,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'Present Days',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: isDark
                                      ? const Color(0xFF94A3B8)
                                      : const Color(0xFF64748B),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                (emp.status == 'Inactive' || emp.presentDays == null || emp.totalWorkingDays == null)
                                    ? '--'
                                    : '${emp.presentDays! % 1 == 0 ? emp.presentDays!.toInt().toString() : emp.presentDays!.toString()} / ${emp.totalWorkingDays}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF6366F1),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String text, bool isDark) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 12,
          color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
