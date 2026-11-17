import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';
import '../../models/invoice_model.dart';
import '../../models/quotation_model.dart';
import '../../utils/workspace_utils.dart';
import 'admin_invoices_screen.dart';
import 'admin_quotations_screen.dart';
import 'admin_performance_invoice_screen.dart';

// ---- Expense Model & Provider for Accounting Overview ----
class ExpenseModel {
  final String id;
  final String title;
  final String category;
  final double amount;
  final DateTime date;
  final String? notes;

  ExpenseModel({
    required this.id,
    required this.title,
    required this.category,
    required this.amount,
    required this.date,
    this.notes,
  });
}

class ExpensesNotifier extends StateNotifier<List<ExpenseModel>> {
  ExpensesNotifier() : super(const []);

  void add(ExpenseModel exp) => state = [exp, ...state];
  void delete(String id) => state = state.where((e) => e.id != id).toList();
}

final expensesProvider =
    StateNotifierProvider<ExpensesNotifier, List<ExpenseModel>>((ref) {
  return ExpensesNotifier();
});

class AdminAccountingScreen extends ConsumerWidget {
  const AdminAccountingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DefaultTabController(
      length: 4,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Accounting & Finance",
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "Financial overview, invoices, and performance.",
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: () => _showNewEntryDialog(context, ref, isDark),
                  icon: Icon(
                    LucideIcons.filePlus2,
                    size: 16,
                    color: isDark ? AppColors.primaryLight : AppColors.primary,
                  ),
                  label: Text(
                    "New Entry",
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppColors.primaryLight : AppColors.primary,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDark
                        ? const Color(0xFF0F172A)
                        : const Color(0xFFF1F5F9),
                    foregroundColor:
                        isDark ? AppColors.primaryLight : AppColors.primary,
                    side: BorderSide(
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE2E8F0),
                    ),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999)),
                    elevation: 0,
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Container(
              decoration: BoxDecoration(
                color: isDark ? AppColors.surfaceDark : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? Colors.white10 : Colors.black12,
                ),
              ),
              child: TabBar(
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: AppColors.primary.withValues(alpha: 0.1),
                ),
                labelColor: AppColors.primary,
                unselectedLabelColor: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
                labelStyle: const TextStyle(fontWeight: FontWeight.bold),
                tabs: const [
                  Tab(text: "Overview"),
                  Tab(text: "Invoices"),
                  Tab(text: "Quotations"),
                  Tab(text: "Performance Invoice"),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          Expanded(
            child: TabBarView(
              children: [
                _buildOverviewTab(context, ref, isDark),
                const AdminInvoicesScreen(),
                const AdminQuotationsScreen(),
                const AdminPerformanceInvoiceScreen(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewTab(BuildContext context, WidgetRef ref, bool isDark) {
    final invoices = ref.watch(invoicesProvider);
    final expenses = ref.watch(expensesProvider);
    final fmt = NumberFormat('#,##,###', 'en_IN');

    final paidInvoices = invoices.where((i) => i.status == 'Paid').toList();
    final pendingInvoices = invoices.where((i) => i.status != 'Paid').toList();
    final totalRevenue = paidInvoices.fold<double>(0, (s, i) => s + i.amount);
    final pendingDues = pendingInvoices.fold<double>(0, (s, i) => s + i.amount);
    final totalExpenses = expenses.fold<double>(0, (s, e) => s + e.amount);
    final netProfit = totalRevenue - totalExpenses;

    // Combined unified recent transactions (Invoices + Expenses)
    final combinedTransactions = <_OverviewTransaction>[
      ...invoices.map((inv) => _OverviewTransaction(
            title: inv.clientName.isNotEmpty ? inv.clientName : 'Client Invoice',
            subtitle: "${DateFormat('dd MMM yyyy').format(inv.invoiceDate)} • Ref: ${inv.invoiceNumber}",
            date: inv.invoiceDate,
            amount: inv.amount,
            isIncome: true,
            status: inv.status,
            isPaid: inv.status == 'Paid',
          )),
      ...expenses.map((exp) => _OverviewTransaction(
            title: exp.title,
            subtitle: "${DateFormat('dd MMM yyyy').format(exp.date)} • Expense: ${exp.category}",
            date: exp.date,
            amount: exp.amount,
            isIncome: false,
            status: 'Expense',
            isPaid: true,
          )),
    ]..sort((a, b) => b.date.compareTo(a.date));

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              int crossAxisCount = 4;
              if (constraints.maxWidth < 600) {
                crossAxisCount = 1;
              } else if (constraints.maxWidth < 900) {
                crossAxisCount = 2;
              } else if (constraints.maxWidth < 1200) {
                crossAxisCount = 3;
              }

              return GridView.count(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 1.5,
                children: [
                  _StatCard(
                    title: "Total Revenue",
                    amount: "₹ ${fmt.format(totalRevenue.toInt())}",
                    icon: LucideIcons.trendingUp,
                    color: AppColors.success,
                    isDark: isDark,
                  ),
                  _StatCard(
                    title: "Total Expenses",
                    amount: "₹ ${fmt.format(totalExpenses.toInt())}",
                    icon: LucideIcons.trendingDown,
                    color: AppColors.error,
                    isDark: isDark,
                  ),
                  _StatCard(
                    title: "Pending Dues",
                    amount: "₹ ${fmt.format(pendingDues.toInt())}",
                    icon: LucideIcons.clock,
                    color: AppColors.warning,
                    isDark: isDark,
                  ),
                  _StatCard(
                    title: "Net Profit",
                    amount: "₹ ${fmt.format(netProfit.toInt())}",
                    icon: LucideIcons.indianRupee,
                    color: netProfit >= 0 ? AppColors.primary : AppColors.error,
                    isDark: isDark,
                  ),
                ],
              );
            },
          ),

          const SizedBox(height: 32),

          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? Colors.white10 : Colors.black12,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      "Recent Transactions",
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                    Text(
                      combinedTransactions.isEmpty
                          ? "No transactions yet"
                          : "Showing ${combinedTransactions.length} entries",
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (combinedTransactions.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.receipt, size: 36, color: Colors.grey.shade400),
                          const SizedBox(height: 10),
                          Text(
                            "No financial transactions recorded yet.",
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.textSecondaryLight,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            "Use the 'New Entry' button above to create an Invoice, Expense, or Quotation.",
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? Colors.grey.shade500
                                  : Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: combinedTransactions.length,
                    separatorBuilder: (context, index) => Divider(
                      height: 1,
                      color: isDark ? Colors.white10 : Colors.black12,
                    ),
                    itemBuilder: (context, index) {
                      final tx = combinedTransactions[index];
                      final isExpense = !tx.isIncome;
                      final isPaidIncome = tx.isIncome && tx.isPaid;

                      final icon = isExpense
                          ? LucideIcons.arrowUpRight
                          : isPaidIncome
                              ? LucideIcons.arrowDownLeft
                              : LucideIcons.clock;

                      final color = isExpense
                          ? AppColors.error
                          : isPaidIncome
                              ? AppColors.success
                              : AppColors.warning;

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12.0),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(icon, color: color, size: 18),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tx.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    tx.subtitle,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? AppColors.textSecondaryDark
                                          : AppColors.textSecondaryLight,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                tx.status,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: color,
                                ),
                              ),
                            ),
                            const SizedBox(width: 20),
                            Text(
                              "${isExpense ? '-' : (isPaidIncome ? '+' : '')} ₹ ${fmt.format(tx.amount.toInt())}",
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: color,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Modern New Financial Entry Modal Dialog ──────────────────────────────
  void _showNewEntryDialog(BuildContext context, WidgetRef ref, bool isDark) {
    showWorkspaceDialog(
      context: context,
      builder: (ctx) {
        return _NewEntryDialogContent(isDark: isDark);
      },
    );
  }
}

class _OverviewTransaction {
  final String title;
  final String subtitle;
  final DateTime date;
  final double amount;
  final bool isIncome;
  final String status;
  final bool isPaid;

  _OverviewTransaction({
    required this.title,
    required this.subtitle,
    required this.date,
    required this.amount,
    required this.isIncome,
    required this.status,
    required this.isPaid,
  });
}

class _StatCard extends StatelessWidget {
  final String title;
  final String amount;
  final IconData icon;
  final Color color;
  final bool isDark;

  const _StatCard({
    required this.title,
    required this.amount,
    required this.icon,
    required this.color,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            amount,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 24),
          ),
        ],
      ),
    );
  }
}

// ─── Entry Dialog Content (Supports Invoice, Expense, Quotation) ───────────
class _NewEntryDialogContent extends ConsumerStatefulWidget {
  final bool isDark;
  const _NewEntryDialogContent({required this.isDark});

  @override
  ConsumerState<_NewEntryDialogContent> createState() =>
      _NewEntryDialogContentState();
}

class _NewEntryDialogContentState extends ConsumerState<_NewEntryDialogContent> {
  int _selectedTab = 0; // 0 = Invoice, 1 = Expense, 2 = Quotation
  final _formKey = GlobalKey<FormState>();

  // Invoice Controllers
  late TextEditingController _invNumCtrl;
  late TextEditingController _invClientCtrl;
  late TextEditingController _invCompanyCtrl;
  late TextEditingController _invAmountCtrl;
  String _invStatus = 'Pending';
  DateTime _invDueDate = DateTime.now().add(const Duration(days: 30));

  // Expense Controllers
  final _expTitleCtrl = TextEditingController();
  final _expAmountCtrl = TextEditingController();
  final _expNotesCtrl = TextEditingController();
  String _expCategory = 'Office Supplies';
  DateTime _expDate = DateTime.now();

  // Quotation Controllers
  late TextEditingController _quoNumCtrl;
  final _quoClientCtrl = TextEditingController();
  final _quoCompanyCtrl = TextEditingController();
  final _quoAmountCtrl = TextEditingController();
  final _quoDescCtrl = TextEditingController();
  String _quoStatus = 'Sent';
  DateTime _quoValidTill = DateTime.now().add(const Duration(days: 15));

  @override
  void initState() {
    super.initState();
    final randomSuffix = (10000 + DateTime.now().millisecond * 89 % 90000).toString();
    _invNumCtrl = TextEditingController(text: 'INV-$randomSuffix');
    _invClientCtrl = TextEditingController();
    _invCompanyCtrl = TextEditingController();
    _invAmountCtrl = TextEditingController();

    _quoNumCtrl = TextEditingController(text: 'QT-$randomSuffix');
  }

  @override
  void dispose() {
    _invNumCtrl.dispose();
    _invClientCtrl.dispose();
    _invCompanyCtrl.dispose();
    _invAmountCtrl.dispose();

    _expTitleCtrl.dispose();
    _expAmountCtrl.dispose();
    _expNotesCtrl.dispose();

    _quoNumCtrl.dispose();
    _quoClientCtrl.dispose();
    _quoCompanyCtrl.dispose();
    _quoAmountCtrl.dispose();
    _quoDescCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: Padding(
          padding: const EdgeInsets.all(28.0),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Dialog Header
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(LucideIcons.filePlus2,
                            color: AppColors.primary, size: 22),
                      ),
                      const SizedBox(width: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'New Financial Entry',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Record invoice, expense, or quotation in accounting',
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                          ),
                        ],
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(LucideIcons.x, size: 20),
                        style: IconButton.styleFrom(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Segmented Entry Type Selector
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        _typeTab(0, 'Invoice', LucideIcons.fileText),
                        _typeTab(1, 'Expense', LucideIcons.trendingDown),
                        _typeTab(2, 'Quotation', LucideIcons.fileSpreadsheet),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Dynamic Form Body based on _selectedTab
                  if (_selectedTab == 0) _buildInvoiceForm(isDark),
                  if (_selectedTab == 1) _buildExpenseForm(isDark),
                  if (_selectedTab == 2) _buildQuotationForm(isDark),

                  const SizedBox(height: 24),

                  // Action Buttons
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton.icon(
                        onPressed: _saveEntry,
                        icon: const Icon(LucideIcons.check, size: 16),
                        label: Text(
                          _selectedTab == 0
                              ? 'Create Invoice'
                              : _selectedTab == 1
                                  ? 'Record Expense'
                                  : 'Save Quotation',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _typeTab(int index, String label, IconData icon) {
    final isSelected = _selectedTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedTab = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14,
                color: isSelected
                    ? Colors.white
                    : (widget.isDark ? Colors.grey.shade400 : Colors.grey.shade600),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: isSelected
                      ? Colors.white
                      : (widget.isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── 1. Invoice Subform ──────────────────────────────────────────────────
  Widget _buildInvoiceForm(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              flex: 3,
              child: _textInput(
                controller: _invNumCtrl,
                label: 'Invoice Number',
                icon: LucideIcons.hash,
                isDark: isDark,
                validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: _dropdownField(
                label: 'Status',
                value: _invStatus,
                items: const ['Pending', 'Paid', 'Overdue'],
                onChanged: (v) => setState(() => _invStatus = v!),
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _textInput(
                controller: _invClientCtrl,
                label: 'Client Name',
                icon: LucideIcons.user,
                isDark: isDark,
                validator: (v) => v == null || v.trim().isEmpty ? 'Client name required' : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _textInput(
                controller: _invCompanyCtrl,
                label: 'Company Name',
                icon: LucideIcons.building,
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _textInput(
                controller: _invAmountCtrl,
                label: 'Amount (₹)',
                icon: LucideIcons.indianRupee,
                isDark: isDark,
                keyboardType: TextInputKey.number,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Enter amount';
                  final parsed = double.tryParse(v);
                  if (parsed == null || parsed <= 0) return 'Valid amount required';
                  return null;
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _datePickerField(
                label: 'Due Date',
                selectedDate: _invDueDate,
                onSelect: (dt) => setState(() => _invDueDate = dt),
                isDark: isDark,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ─── 2. Expense Subform ──────────────────────────────────────────────────
  Widget _buildExpenseForm(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              flex: 3,
              child: _textInput(
                controller: _expTitleCtrl,
                label: 'Expense Description',
                icon: LucideIcons.tag,
                isDark: isDark,
                validator: (v) => v == null || v.trim().isEmpty ? 'Description required' : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: _dropdownField(
                label: 'Category',
                value: _expCategory,
                items: const [
                  'Office Supplies',
                  'Hosting / Cloud',
                  'Rent / Utilities',
                  'Vendor Payment',
                  'Salaries',
                  'Miscellaneous',
                ],
                onChanged: (v) => setState(() => _expCategory = v!),
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _textInput(
                controller: _expAmountCtrl,
                label: 'Amount (₹)',
                icon: LucideIcons.indianRupee,
                isDark: isDark,
                keyboardType: TextInputKey.number,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Enter amount';
                  final parsed = double.tryParse(v);
                  if (parsed == null || parsed <= 0) return 'Valid amount required';
                  return null;
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _datePickerField(
                label: 'Expense Date',
                selectedDate: _expDate,
                onSelect: (dt) => setState(() => _expDate = dt),
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _textInput(
          controller: _expNotesCtrl,
          label: 'Notes / Vendor Info (Optional)',
          icon: LucideIcons.fileText,
          isDark: isDark,
        ),
      ],
    );
  }

  // ─── 3. Quotation Subform ────────────────────────────────────────────────
  Widget _buildQuotationForm(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              flex: 3,
              child: _textInput(
                controller: _quoNumCtrl,
                label: 'Quotation Number',
                icon: LucideIcons.hash,
                isDark: isDark,
                validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: _dropdownField(
                label: 'Status',
                value: _quoStatus,
                items: const ['Sent', 'Pending', 'Approved', 'Rejected'],
                onChanged: (v) => setState(() => _quoStatus = v!),
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _textInput(
                controller: _quoClientCtrl,
                label: 'Client Name',
                icon: LucideIcons.user,
                isDark: isDark,
                validator: (v) => v == null || v.trim().isEmpty ? 'Client name required' : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _textInput(
                controller: _quoCompanyCtrl,
                label: 'Company Name',
                icon: LucideIcons.building,
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _textInput(
                controller: _quoAmountCtrl,
                label: 'Quoted Amount (₹)',
                icon: LucideIcons.indianRupee,
                isDark: isDark,
                keyboardType: TextInputKey.number,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Enter amount';
                  final parsed = double.tryParse(v);
                  if (parsed == null || parsed <= 0) return 'Valid amount required';
                  return null;
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _datePickerField(
                label: 'Valid Till',
                selectedDate: _quoValidTill,
                onSelect: (dt) => setState(() => _quoValidTill = dt),
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _textInput(
          controller: _quoDescCtrl,
          label: 'Scope / Description (Optional)',
          icon: LucideIcons.alignLeft,
          isDark: isDark,
        ),
      ],
    );
  }

  // ─── Save Action Handler ──────────────────────────────────────────────────
  void _saveEntry() {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedTab == 0) {
      // 1. Save Invoice
      final amount = double.tryParse(_invAmountCtrl.text.trim()) ?? 0;
      final newInv = InvoiceModel(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        invoiceNumber: _invNumCtrl.text.trim(),
        leadId: '',
        leadName: _invClientCtrl.text.trim(),
        clientName: _invClientCtrl.text.trim(),
        companyName: _invCompanyCtrl.text.trim(),
        amount: amount,
        status: _invStatus,
        invoiceDate: DateTime.now(),
        dueDate: _invDueDate,
        createdAt: DateTime.now(),
      );

      ref.read(invoicesProvider.notifier).add(newInv);

      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Invoice ${newInv.invoiceNumber} recorded successfully!'),
          backgroundColor: AppColors.success,
        ),
      );
    } else if (_selectedTab == 1) {
      // 2. Save Expense
      final amount = double.tryParse(_expAmountCtrl.text.trim()) ?? 0;
      final newExp = ExpenseModel(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        title: _expTitleCtrl.text.trim(),
        category: _expCategory,
        amount: amount,
        date: _expDate,
        notes: _expNotesCtrl.text.trim(),
      );

      ref.read(expensesProvider.notifier).add(newExp);

      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Expense "${newExp.title}" (₹${newExp.amount.toInt()}) recorded!'),
          backgroundColor: AppColors.error,
        ),
      );
    } else {
      // 3. Save Quotation
      final amount = double.tryParse(_quoAmountCtrl.text.trim()) ?? 0;
      final newQuo = QuotationModel(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        quotationNumber: _quoNumCtrl.text.trim(),
        leadId: '',
        leadName: _quoClientCtrl.text.trim(),
        clientName: _quoClientCtrl.text.trim(),
        companyName: _quoCompanyCtrl.text.trim(),
        amount: amount,
        date: DateTime.now(),
        validTill: _quoValidTill,
        description: _quoDescCtrl.text.trim(),
        status: _quoStatus,
        assignedTo: 'Admin',
        createdAt: DateTime.now(),
      );

      ref.read(quotationsProvider.notifier).add(newQuo);

      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Quotation ${newQuo.quotationNumber} saved successfully!'),
          backgroundColor: AppColors.primary,
        ),
      );
    }
  }

  // ─── Shared UI Helpers ────────────────────────────────────────────────────
  Widget _textInput({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required bool isDark,
    TextInputKey keyboardType = TextInputKey.text,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType == TextInputKey.number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      validator: validator,
      style: TextStyle(
        fontSize: 13,
        color: isDark ? Colors.white : Colors.black87,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(fontSize: 12, color: Colors.grey.shade500),
        prefixIcon: Icon(icon, size: 16, color: Colors.grey.shade500),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: isDark ? Colors.white12 : Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: isDark ? Colors.white12 : Colors.grey.shade300),
        ),
      ),
    );
  }

  Widget _dropdownField({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
    required bool isDark,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      items: items
          .map((i) => DropdownMenuItem(value: i, child: Text(i, style: const TextStyle(fontSize: 13))))
          .toList(),
      onChanged: onChanged,
      style: TextStyle(
        fontSize: 13,
        color: isDark ? Colors.white : Colors.black87,
      ),
      dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(fontSize: 12, color: Colors.grey.shade500),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: isDark ? Colors.white12 : Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: isDark ? Colors.white12 : Colors.grey.shade300),
        ),
      ),
    );
  }

  Widget _datePickerField({
    required String label,
    required DateTime selectedDate,
    required ValueChanged<DateTime> onSelect,
    required bool isDark,
  }) {
    return InkWell(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: selectedDate,
          firstDate: DateTime(2020),
          lastDate: DateTime(2035),
        );
        if (picked != null) onSelect(picked);
      },
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          prefixIcon: const Icon(LucideIcons.calendar, size: 16),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: isDark ? Colors.white12 : Colors.grey.shade300),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: isDark ? Colors.white12 : Colors.grey.shade300),
          ),
        ),
        child: Text(
          DateFormat('dd MMM yyyy').format(selectedDate),
          style: TextStyle(
            fontSize: 13,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
      ),
    );
  }
}

enum TextInputKey { text, number }
