import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/salary_breakdown.dart';
import '../theme/app_colors.dart';
import 'common/custom_overlay_dropdown.dart';
import '../theme/glass_styles.dart';

import '../screens/admin/admin_employees_screen.dart';
import 'package:project_office/utils/workspace_utils.dart'; // provides Employee model & provider

/// A dialog/screen that displays a list of employees with salary breakdowns.
///
/// This widget uses a [DataTable] for tabular layout and wraps each row in a
/// [MouseRegion] to detect hover. When a row is hovered, a glass‑morphism tooltip
/// appears, showing the earnings and deductions breakdown calculated via
/// [SalaryBreakdown].
class SalaryListDialog extends ConsumerStatefulWidget {
  const SalaryListDialog({super.key});

  @override
  ConsumerState<SalaryListDialog> createState() => _SalaryListDialogState();
}

class _SalaryListDialogState extends ConsumerState<SalaryListDialog> {
  // Overlay entry for the tooltip.
  OverlayEntry? _overlayEntry;

  @override
  void dispose() {
    _removeOverlay();
    super.dispose();
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _showOverlay(BuildContext context, Offset position, Employee employee) {
    _removeOverlay();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final overlay = Overlay.of(context);
    final salary = SalaryBreakdown(grossSalary: employee.salary);
    _overlayEntry = OverlayEntry(
      builder: (_) => Positioned(
        left: position.dx + 16,
        top: position.dy - 8,
        child: Material(
          color: Colors.transparent,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Container(
                width: 260,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E293B).withValues(alpha: 0.9)
                      : Colors.white.withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.15)
                        : Colors.black.withValues(alpha: 0.1),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.1),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Earnings',
                      style: TextStyle(
                        color: isDark ? Colors.white70 : Colors.black87,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _detailRow('Basic', salary.basicSalary, isDark: isDark),
                    _detailRow('HRA', salary.hra, isDark: isDark),
                    _detailRow(
                      'Special Allowance',
                      salary.specialAllowance,
                      isDark: isDark,
                    ),
                    Divider(color: isDark ? Colors.white30 : Colors.black26),
                    Text(
                      'Deductions',
                      style: TextStyle(
                        color: isDark ? Colors.white70 : Colors.black87,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _detailRow(
                      'PF',
                      salary.pfDeduction,
                      isNegative: true,
                      isDark: isDark,
                    ),
                    _detailRow(
                      'TDS',
                      salary.tds,
                      isNegative: true,
                      isDark: isDark,
                    ),
                    Divider(color: isDark ? Colors.white30 : Colors.black26),
                    _detailRow(
                      'Net Take‑Home',
                      salary.netInHand,
                      isBold: true,
                      isDark: isDark,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_overlayEntry!);
  }

  Widget _detailRow(
    String label,
    double amount, {
    bool isNegative = false,
    bool isBold = false,
    required bool isDark,
  }) {
    final amountStr = 'Rs. ${amount.toStringAsFixed(0)}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: isDark ? Colors.white70 : Colors.black54,
              fontSize: 12,
            ),
          ),
          Text(
            isNegative ? '-$amountStr' : amountStr,
            style: TextStyle(
              color: isNegative
                  ? Colors.redAccent
                  : (isDark ? Colors.white : Colors.black87),
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final employees = ref.watch(employeesProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Dialog(
      insetPadding: const EdgeInsets.all(32),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: GlassStyles.blurWrapper(
        sigma: 20.0,
        child: Container(
          constraints: const BoxConstraints(maxHeight: 650, maxWidth: 1100),
          padding: const EdgeInsets.all(32),
          decoration: GlassStyles.containerDecoration(context).copyWith(
            color: isDark
                ? AppColors.glassBackgroundDark.withValues(alpha: 0.7)
                : AppColors.glassBackgroundLight.withValues(alpha: 0.8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    alignment: Alignment.center,
                    child: const Icon(
                      LucideIcons.banknote,
                      color: AppColors.primary,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Salary & Payroll Management',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Hover over employee names to see complete salary breakdowns',
                        style: TextStyle(
                          color: isDark ? Colors.white60 : Colors.black54,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    showCheckboxColumn: false,
                    headingRowColor: WidgetStateProperty.all(
                      AppColors.primary.withValues(alpha: 0.1),
                    ),
                    dataRowColor: WidgetStateProperty.resolveWith<Color?>((
                      states,
                    ) {
                      if (states.contains(WidgetState.hovered)) {
                        return AppColors.primary.withValues(alpha: 0.05);
                      }
                      return null;
                    }),
                    columnSpacing: 24,
                    columns: const [
                      DataColumn(label: Text('Avatar')),
                      DataColumn(label: Text('Name')),
                      DataColumn(label: Text('Role')),
                      DataColumn(label: Text('Department')),
                      DataColumn(label: Text('Gross Salary')),
                      DataColumn(label: Text('Total Deductions')),
                      DataColumn(label: Text('Net In‑Hand')),
                      DataColumn(label: Text('Status')),
                      DataColumn(label: Text('Actions')),
                    ],
                    rows: employees.map((e) {
                      final salary = SalaryBreakdown(grossSalary: e.salary);
                      return DataRow(
                        cells: [
                          DataCell(
                            MouseRegion(
                              onEnter: (event) =>
                                  _showOverlay(context, event.position, e),
                              onExit: (_) => _removeOverlay(),
                              child: CircleAvatar(
                                radius: 16,
                                backgroundColor: AppColors.primary.withValues(
                                  alpha: 0.15,
                                ),
                                child: Text(
                                  e.name[0],
                                  style: const TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          DataCell(
                            MouseRegion(
                              onEnter: (event) =>
                                  _showOverlay(context, event.position, e),
                              onExit: (_) => _removeOverlay(),
                              child: Text(
                                e.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          DataCell(Text(e.role)),
                          DataCell(
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                e.department,
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                          DataCell(Text('Rs. ${e.salary.toStringAsFixed(0)}')),
                          DataCell(
                            Text(
                              'Rs. ${salary.totalDeductions.toStringAsFixed(0)}',
                            ),
                          ),
                          DataCell(
                            Text('Rs. ${salary.netInHand.toStringAsFixed(0)}'),
                          ),
                          DataCell(
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    (e.status == 'Credited'
                                            ? AppColors.success
                                            : AppColors.warning)
                                        .withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                e.status,
                                style: TextStyle(
                                  color: e.status == 'Credited'
                                      ? AppColors.success
                                      : AppColors.warning,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                          DataCell(
                            IconButton(
                              icon: const Icon(LucideIcons.pencil, size: 18),
                              tooltip: 'Edit',
                              onPressed: () {
                                _showEditDialog(context, e);
                              },
                            ),
                          ),
                        ],
                        // Hover handling – we use onSelectChanged to capture pointer location
                        onSelectChanged: (_) {},
                        // Wrap the whole row in a MouseRegion via custom builder (not directly supported)
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEditDialog(BuildContext context, Employee employee) {
    final salaryController = TextEditingController(
      text: employee.salary.toStringAsFixed(0),
    );
    String selectedStatus = employee.status;
    final statuses = ['Active', 'Inactive', 'Pending', 'Credited'];
    if (!statuses.contains(selectedStatus)) {
      selectedStatus = 'Active';
    }

    showWorkspaceDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text('Edit Salary - ${employee.name}'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: salaryController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Gross Salary (Rs.)',
                    ),
                  ),
                  const SizedBox(height: 16),
                  CustomOverlayDropdown<String>(
                    label: 'Status',
                    value: selectedStatus,
                    items: statuses,
                    itemLabel: (s) => s,
                    isDark: Theme.of(context).brightness == Brightness.dark,
                    onChanged: (val) {
                      setState(() => selectedStatus = val);
                    },
                  ),
                ],
              ),
              actions: [
                OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    foregroundColor: const Color(0xFF475569),
                    side: const BorderSide(color: Color(0xFF475569), width: 1.0),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    foregroundColor: const Color(0xFF0F172A),
                    side: const BorderSide(color: Color(0xFF475569), width: 1.0),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  ),
                  onPressed: () {
                    final newSalary =
                        double.tryParse(salaryController.text) ??
                        employee.salary;
                    final updated = Employee(
                      id: employee.id,
                      employeeId: employee.employeeId,
                      name: employee.name,
                      email: employee.email,
                      phone: employee.phone,
                      role: employee.role,
                      designation: employee.designation,
                      department: employee.department,
                      status: selectedStatus,
                      passwordStatus: employee.passwordStatus,
                      joinDate: employee.joinDate,
                      salary: newSalary,
                    );
                    ref
                        .read(employeesProvider.notifier)
                        .updateEmployee(updated);
                    Navigator.pop(ctx);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
