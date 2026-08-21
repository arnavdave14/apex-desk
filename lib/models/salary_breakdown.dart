/// Salary breakdown calculator.
///
/// Given a [grossSalary], it computes the standard Indian salary structure:
/// Basic (40%), HRA (20%), Special Allowance (remainder),
/// PF (12% of basic), and TDS (10% of gross).
class SalaryBreakdown {
  final double grossSalary;

  SalaryBreakdown({required this.grossSalary});

  /// 40% of gross
  double get basicSalary => grossSalary * 0.40;

  /// 20% of gross
  double get hra => grossSalary * 0.20;

  /// Remainder after Basic + HRA
  double get specialAllowance => grossSalary - basicSalary - hra;

  /// 12% of basic salary
  double get pfDeduction => basicSalary * 0.12;

  /// 10% of gross salary
  double get tds => grossSalary * 0.10;

  /// PF + TDS
  double get totalDeductions => pfDeduction + tds;

  /// Gross minus total deductions
  double get netInHand => grossSalary - totalDeductions;
}
