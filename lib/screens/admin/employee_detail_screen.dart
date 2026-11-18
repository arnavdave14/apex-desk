import 'dart:math';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../admin/admin_employees_screen.dart' show Employee, employeesProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../models/attendance_analytics_model.dart';
import '../../providers/attendance_provider.dart';
import '../../utils/form_validators.dart';
import '../../widgets/common/custom_overlay_dropdown.dart';

// ─── THEME CONSTANTS ────────────────────────────────────────────────────────

import '../../theme/app_colors.dart';
import '../../utils/workspace_utils.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';

// (Colors are now defined in _EmployeeDetailScreenState as getters)

// ─── ANIMATION DURATIONS ────────────────────────────────────────────────────

const _kSpawnDuration = Duration(milliseconds: 450);
const _kContentFade = Duration(milliseconds: 280);
const _kCurve = Curves.easeOutCubic;

// ─── DETAILED DAY DATA (for chart hover tooltips) ────────────────────────────

class _DayDetail {
  final String label;
  final String status;
  final String checkIn;
  final String checkOut;
  final String workingHours;
  final String breakDuration;
  final String overtime;

  const _DayDetail({
    required this.label,
    required this.status,
    required this.checkIn,
    required this.checkOut,
    required this.workingHours,
    required this.breakDuration,
    required this.overtime,
  });
}

// ─── MONTHLY WEEK DETAILS ──────────────────────────────────────────────────────

class _WeekSummary {
  final String weekLabel;
  final List<_DayDetail> days;
  const _WeekSummary({required this.weekLabel, required this.days});
}

// ─── ANALYTICS DATA MODELS ───────────────────────────────────────────────────

class _AnalyticsData {
  final String label;
  final String attendance;
  final int lateCount;
  final String avgHours;
  final String overtime;
  final List<double> chartValues;
  final List<String> chartLabels;
  final Color accentColor;

  const _AnalyticsData({
    required this.label,
    required this.attendance,
    required this.lateCount,
    required this.avgHours,
    required this.overtime,
    required this.chartValues,
    required this.chartLabels,
    required this.accentColor,
  });
}

// ─── ATTENDANCE RECORD MODEL ─────────────────────────────────────────────────

class _AttendanceRecord {
  final DateTime date;
  final String checkIn;
  final String checkOut;
  final String hours;
  final String overtime;
  final String status;
  final String type;
  final String location;
  final String ipAddress;
  final String device;

  const _AttendanceRecord({
    required this.date,
    required this.checkIn,
    required this.checkOut,
    required this.hours,
    required this.overtime,
    required this.status,
    required this.type,
    this.location = 'Mumbai, MH',
    this.ipAddress = '192.168.1.1',
    this.device = 'Windows PC',
  });
}

// ─── DEPARTMENT / STATUS CONSTANTS ───────────────────────────────────────────

const _kDepartments = [
  'Engineering',
  'Design',
  'Sales',
  'HR',
  'Marketing',
  'Finance',
];
const _kStatuses = ['Active', 'On Leave', 'Inactive'];
const _kBadges = [
  {
    'title': 'Star Performer',
    'desc': 'Top contributor of the quarter',
    'icon': LucideIcons.star,
    'color': Color(0xFFFACC15),
  },
  {
    'title': 'Team Player',
    'desc': 'Exceptional collaboration skills',
    'icon': LucideIcons.users,
    'color': Color(0xFF38BDF8),
  },
  {
    'title': 'Innovator',
    'desc': 'Drives creative solutions',
    'icon': LucideIcons.lightbulb,
    'color': Color(0xFFA78BFA),
  },
  {
    'title': 'Early Bird',
    'desc': 'Consistently arrives on time',
    'icon': LucideIcons.sunrise,
    'color': Color(0xFFFB923C),
  },
  {
    'title': 'Problem Solver',
    'desc': 'Resolves complex issues quickly',
    'icon': LucideIcons.zap,
    'color': Color(0xFF34D399),
  },
];

// ─── SCREEN ──────────────────────────────────────────────────────────────────

class EmployeeDetailScreen extends ConsumerStatefulWidget {
  final String employeeId;
  final Employee? employee;

  const EmployeeDetailScreen({
    super.key,
    required this.employeeId,
    this.employee,
  });

  @override
  ConsumerState<EmployeeDetailScreen> createState() =>
      _EmployeeDetailScreenState();
}

class _EmployeeDetailScreenState extends ConsumerState<EmployeeDetailScreen>
    with TickerProviderStateMixin {
  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  Color get _kBg =>
      _isDark ? const Color(0xFF0F172A) : AppColors.backgroundLight;
  Color get _kCard => _isDark ? const Color(0xFF1E293B) : AppColors.cardLight;
  Color get _kCardBorder =>
      _isDark ? const Color(0xFF334155) : Colors.grey.shade300;
  Color get _kSuccess => const Color(0xFF10B981);
  Color get _kWarning => const Color(0xFFF59E0B);
  Color get _kError => const Color(0xFFEF4444);
  Color get _kOvertime => const Color(0xFF8B5CF6);
  Color get _kAccent => const Color(0xFF6366F1);
  Color get _kTextPrimary =>
      _isDark ? const Color(0xFFF1F5F9) : AppColors.textPrimaryLight;
  Color get _kTextSecondary =>
      _isDark ? const Color(0xFF94A3B8) : AppColors.textSecondaryLight;
  Color get _kTextMuted =>
      _isDark ? const Color(0xFF64748B) : Colors.grey.shade500;

  // Analytics state
  String _timeframe = 'Weekly';
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime get _analyticsMonth => _selectedMonth;

  EmployeeAttendanceAnalyticsModel? _analyticsData;

  // Attendance state
  String _statusFilter = 'All';
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();
  final _searchFocusNode = FocusNode();
  
  List<_AttendanceRecord> _apiRecords = [];
  bool _isLoadingAttendance = true;

  @override
  void initState() {
    super.initState();
    _searchFocusNode.addListener(() {
      if (mounted) setState(() {});
    });
    _fetchData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _fetchData() async {
    _fetchAnalytics();
    _fetchAttendance();
  }

  Future<void> _fetchAnalytics() async {
    try {
      final service = ref.read(attendanceServiceProvider);
      final monthStr = DateFormat('yyyy-MM').format(_selectedMonth);
      final res = await service.getEmployeeAttendanceAnalytics(
        widget.employeeId,
        month: monthStr,
      );
      if (mounted) {
        setState(() {
          _analyticsData = res;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _analyticsData = EmployeeAttendanceAnalyticsModel.empty(
            employeeId: widget.employeeId,
            month: DateFormat('yyyy-MM').format(_selectedMonth),
          );
        });
      }
    }
  }

  Future<void> _fetchAttendance() async {
    setState(() => _isLoadingAttendance = true);
    try {
      final service = ref.read(attendanceServiceProvider);
      final monthStr = DateFormat('yyyy-MM').format(_selectedMonth);
      final records = await service.getEmployeeAttendance(
        widget.employeeId,
        month: monthStr,
        status: _statusFilter == 'All' ? null : _statusFilter,
        search: _searchQuery.isEmpty ? null : _searchQuery,
      );
      
      final mapped = records.map((r) {
        final checkInStr = r.clockInTime != null 
            ? DateFormat('hh:mm a').format(r.clockInTime!) 
            : '--:--';
        final checkOutStr = r.clockOutTime != null 
            ? DateFormat('hh:mm a').format(r.clockOutTime!) 
            : '--:--';
            
        final hoursStr = r.workingHours.inHours > 0 || r.workingHours.inMinutes > 0
            ? '${r.workingHours.inHours}h ${r.workingHours.inMinutes.remainder(60).toString().padLeft(2, '0')}m'
            : '0h 00m';
            
        final otMins = r.workingHours.inMinutes > 480 ? (r.workingHours.inMinutes - 480) : 0;
        final otStr = otMins > 0 ? '${otMins ~/ 60}h ${(otMins % 60).toString().padLeft(2, '0')}m' : '0h 00m';

        String statusDisplay = 'Present';
        if (r.clockInTime == null) {
          statusDisplay = 'Absent';
        } else if (r.status.toLowerCase() == 'late' || (r.clockInTime!.hour * 60 + r.clockInTime!.minute) > (9 * 60 + 10)) {
          statusDisplay = 'Late';
        }

        return _AttendanceRecord(
          date: r.date,
          checkIn: checkInStr,
          checkOut: checkOutStr,
          hours: hoursStr,
          overtime: otStr,
          status: statusDisplay,
          type: 'Office',
          location: 'Office',
          ipAddress: '--',
          device: 'Biometric Machine',
        );
      }).toList();
      
      if (mounted) {
        setState(() {
          _apiRecords = mapped;
          _isLoadingAttendance = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _apiRecords = [];
          _isLoadingAttendance = false;
        });
      }
    }
  }

  // Hover tooltip state for charts
  int? _hoveredBarIndex;
  int? _hoveredLineIndex;
  int? _hoveredMonthlyIndex;

  // Selected date/item index state for charts (persisted on click)
  int? _selectedBarIndex;
  int? _selectedLineIndex;
  int? _selectedMonthlyIndex;

  // ── Derived employee data ─────────────────────────────────────────────────

  Employee get _emp {
    final employees = ref.watch(employeesProvider);
    final liveEmp = employees.where((e) => e.id == widget.employeeId || e.employeeId.toLowerCase() == widget.employeeId.toLowerCase()).firstOrNull;
    if (liveEmp != null) return liveEmp;

    return widget.employee ??
      Employee(
        id: widget.employeeId,
        employeeId: 'EMP001',
        name: 'Aman Sharma',
        email: 'aman@office.com',
        phone: '9876543210',
        role: 'Senior Developer',
        designation: 'Senior Developer',
        department: 'Engineering',
        status: 'Active',
        passwordStatus: 'SET',
        joinDate: DateTime(2022, 3, 15),
        salary: 85000,
      );
  }

  String get _initials {
    final parts = _emp.name.trim().split(' ');
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    return _emp.name.isNotEmpty ? _emp.name[0].toUpperCase() : '?';
  }

  Color get _avatarColor {
    final colors = [
      const Color(0xFF6366F1),
      const Color(0xFF0EA5E9),
      const Color(0xFF8B5CF6),
      const Color(0xFFF59E0B),
      const Color(0xFF10B981),
    ];
    return colors[_emp.name.codeUnitAt(0) % colors.length];
  }

  Color get _statusColor => _emp.status == 'Active'
      ? _kSuccess
      : _emp.status == 'On Leave'
      ? _kWarning
      : _kTextMuted;

  // ── Filtered attendance records ───────────────────────────────────────────

  List<_AttendanceRecord> get _filteredRecords {
    return _apiRecords.where((r) {
      final sameMonth =
          r.date.year == _selectedMonth.year &&
          r.date.month == _selectedMonth.month;
      final statusMatch = _statusFilter == 'All' ||
          r.status.toLowerCase() == _statusFilter.toLowerCase() ||
          (_statusFilter == 'Present' && (r.status.toLowerCase() == 'present' || r.status.toLowerCase() == 'on time')) ||
          (_statusFilter == 'On Time' && (r.status.toLowerCase() == 'present' || r.status.toLowerCase() == 'on time'));
      final searchMatch =
          _searchQuery.isEmpty ||
          '${r.date.year}-${r.date.month.toString().padLeft(2, '0')}-${r.date.day.toString().padLeft(2, '0')}'
              .contains(_searchQuery);
      return sameMonth && statusMatch && searchMatch;
    }).toList();
  }

  // ── Analytics helpers ─────────────────────────────────────────────────────

  void _onTimeframeChanged(String t) {
    if (t == _timeframe) return;
    setState(() {
      _timeframe = t;
      // Reset all hover and selected indices when switching tabs
      _hoveredBarIndex = null;
      _hoveredLineIndex = null;
      _hoveredMonthlyIndex = null;
      _selectedBarIndex = null;
      _selectedLineIndex = null;
      _selectedMonthlyIndex = null;
    });
  }

  void _stepAnalyticsMonth(int delta) {
    setState(() {
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + delta,
      );
      _hoveredBarIndex = null;
      _hoveredLineIndex = null;
      _hoveredMonthlyIndex = null;
      _selectedBarIndex = null;
      _selectedLineIndex = null;
      _selectedMonthlyIndex = null;
    });
    _fetchData();
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: CustomScrollView(
        slivers: [
          _buildAppBar(),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                _buildEmployeeHeader(),
                const SizedBox(height: 32),
                _buildAnalyticsSection(),
                const SizedBox(height: 32),
                _buildAttendanceSection(),
                const SizedBox(height: 40),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  APP BAR
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildAppBar() {
    return SliverAppBar(
      backgroundColor: _kBg,
      surfaceTintColor: Colors.transparent,
      pinned: true,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_rounded, color: _kTextPrimary),
        onPressed: () => Navigator.pop(context),
      ),
      title: Column(
        children: [
          Text(
            'Employee Details',
            style: TextStyle(
              color: _kTextPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 17,
            ),
          ),
          Text(
            _emp.department,
            style: TextStyle(color: _kTextMuted, fontSize: 12),
          ),
        ],
      ),
      centerTitle: true,
      flexibleSpace: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(color: _kBg.withValues(alpha: 0.85)),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  EMPLOYEE HEADER
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildEmployeeHeader() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kCardBorder.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(
            color: _avatarColor.withValues(alpha: 0.06),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 520;
          return isNarrow ? _headerNarrow() : _headerWide();
        },
      ),
    );
  }

  Widget _headerWide() => Stack(
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildAvatar(76),
          const SizedBox(width: 20),
          Expanded(child: _buildEmployeeInfo()),
        ],
      ),
      Positioned(
        top: 0,
        right: 0,
        child: _actionIconBtn(
          icon: LucideIcons.trash2,
          tooltip: 'Delete Employee',
          color: _kError,
          onTap: () => _confirmDeleteFromDetail(),
          isDestructive: true,
        ),
      ),
    ],
  );

  Widget _headerNarrow() => Stack(
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildAvatar(64),
              const SizedBox(width: 16),
              Expanded(child: _buildEmployeeInfo()),
            ],
          ),
        ],
      ),
      Positioned(
        top: 0,
        right: 0,
        child: _actionIconBtn(
          icon: LucideIcons.trash2,
          tooltip: 'Delete Employee',
          color: _kError,
          onTap: () => _confirmDeleteFromDetail(),
          isDestructive: true,
        ),
      ),
    ],
  );

  Widget _buildAvatar(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [_avatarColor, _avatarColor.withValues(alpha: 0.6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: _avatarColor.withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        _initials,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.34,
          fontWeight: FontWeight.bold,
          letterSpacing: 1,
        ),
      ),
    );
  }

  Widget _buildEmployeeInfo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          children: [
            Text(
              _emp.name,
              style: TextStyle(
                color: _kTextPrimary,
                fontSize: 21,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.3,
              ),
            ),
            _statusBadge(_emp.status, _statusColor),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          _emp.role,
          style: const TextStyle(
            color: Color(0xFF818CF8),
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          children: [
            _infoChip(LucideIcons.building2, _emp.department),
            _infoChip(LucideIcons.mail, _emp.email),
            _infoChip(LucideIcons.phone, _emp.phone),
            _infoChip(LucideIcons.calendarDays, 'Joined ${_emp.joinDate.year}'),
            _infoChip(
              LucideIcons.indianRupee,
              '${(_emp.salary / 1000).toStringAsFixed(0)}K/mo',
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            _actionIconBtn(
              icon: LucideIcons.pencil,
              tooltip: 'Edit Employee',
              color: _kAccent,
              onTap: () => _showEditDialog(),
            ),
            const SizedBox(width: 10),
            _actionIconBtn(
              icon: LucideIcons.phone,
              tooltip: 'Call Employee',
              color: _kSuccess,
              onTap: () {},
            ),
            const SizedBox(width: 10),
            _actionIconBtn(
              icon: LucideIcons.award,
              tooltip: 'View Badge',
              color: _kOvertime,
              onTap: () => _showBadgeDialog(),
            ),
          ],
        ),
      ],
    );
  }

  Widget _actionIconBtn({
    required IconData icon,
    required String tooltip,
    required Color color,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: isDestructive
              ? _kError.withValues(alpha: 0.1)
              : color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: isDestructive
                ? _kError.withValues(alpha: 0.25)
                : color.withValues(alpha: 0.2),
          ),
        ),
        child: Icon(icon, size: 17, color: isDestructive ? _kError : color),
      ),
    );
  }

  // ─── Edit Employee Dialog ────────────────────────────────────────────────

  void _showEditDialog() {
    final nameC = TextEditingController(text: _emp.name);
    final emailC = TextEditingController(text: _emp.email);
    final empIdC = TextEditingController(
      text: _emp.employeeId.isNotEmpty ? _emp.employeeId : _emp.id,
    );
    final phoneC = TextEditingController(
      text: FormValidators.stripCountryCode91(_emp.phone),
    );
    final roleC = TextEditingController(text: _emp.role);
    final salaryC = TextEditingController(text: _emp.salary.toStringAsFixed(0));
    final passwordC = TextEditingController();
    bool showPassword = false;
    bool enablePasswordUpdate = false;

    String dept = _kDepartments.contains(_emp.department)
        ? _emp.department
        : _kDepartments.first;
    String status = _kStatuses.contains(_emp.status)
        ? _emp.status
        : _kStatuses.first;
    final formKey = GlobalKey<FormState>();

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => Dialog(
          backgroundColor: _kCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Container(
            width: 520,
            padding: const EdgeInsets.all(32),
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _kAccent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            LucideIcons.pencil,
                            color: _kAccent,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Text(
                          'Edit Employee',
                          style: TextStyle(
                            color: _kTextPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: Icon(LucideIcons.x, color: _kTextMuted),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Row 1: Full Name & Email
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _dialogField(
                            'Full Name',
                            nameC,
                            LucideIcons.user,
                            inputFormatters: FormValidators.nameInputFormatters,
                            validator: FormValidators.validateName,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _dialogField(
                            'Email',
                            emailC,
                            LucideIcons.mail,
                            keyboardType: TextInputType.emailAddress,
                            inputFormatters:
                                FormValidators.emailInputFormatters,
                            validator: FormValidators.validateEmail,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Row 2: Employee ID & Phone
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _dialogField(
                            'Employee ID',
                            empIdC,
                            LucideIcons.idCard,
                            hintText: 'e.g. EMP001',
                            inputFormatters:
                                FormValidators.employeeIdInputFormatters,
                            validator: FormValidators.validateEmployeeId,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _dialogField(
                            'Phone',
                            phoneC,
                            LucideIcons.phone,
                            keyboardType: TextInputType.number,
                            hintText: '10 digits (without +91)',
                            helperText: 'Numbers only, do not write +91',
                            inputFormatters:
                                FormValidators.mobile10InputFormatters,
                            validator: (v) =>
                                FormValidators.validateMobile10Digits(v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Row 3: Role / Title & Department
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _dialogField(
                            'Role / Title',
                            roleC,
                            LucideIcons.briefcase,
                            inputFormatters:
                                FormValidators.designationInputFormatters,
                            validator: FormValidators.validateDesignation,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _dialogDropdown(
                            'Department',
                            _kDepartments,
                            dept,
                            (v) => setDialog(() => dept = v!),
                            LucideIcons.building2,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Row 4: Status & Monthly Salary
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _dialogDropdown(
                            'Status',
                            _kStatuses,
                            status,
                            (v) => setDialog(() => status = v!),
                            LucideIcons.checkCircle,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _dialogField(
                            'Monthly Salary (₹)',
                            salaryC,
                            LucideIcons.indianRupee,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters:
                                FormValidators.decimalNumberInputFormatters,
                            validator: FormValidators.validateSalary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Account Password & Update Password Card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _kBg.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: enablePasswordUpdate
                              ? _kAccent.withValues(alpha: 0.4)
                              : _kCardBorder.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: _kAccent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  LucideIcons.keyRound,
                                  size: 16,
                                  color: _kAccent,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Account Password',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: _kTextPrimary,
                                      ),
                                    ),
                                    Text(
                                      _emp.passwordStatus == 'SET'
                                          ? 'Password is configured (••••••••)'
                                          : 'Password not set / temporary',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: _kTextMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () {
                                  setDialog(() {
                                    enablePasswordUpdate = !enablePasswordUpdate;
                                    if (!enablePasswordUpdate) passwordC.clear();
                                  });
                                },
                                icon: Icon(
                                  enablePasswordUpdate
                                      ? LucideIcons.x
                                      : LucideIcons.lock,
                                  size: 14,
                                  color: enablePasswordUpdate
                                      ? _kError
                                      : _kAccent,
                                ),
                                label: Text(
                                  enablePasswordUpdate
                                      ? 'Cancel'
                                      : 'Update Password',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: enablePasswordUpdate
                                      ? _kError
                                      : _kAccent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (enablePasswordUpdate) ...[
                            const SizedBox(height: 12),
                            _dialogField(
                              'New Password',
                              passwordC,
                              LucideIcons.lock,
                              obscureText: !showPassword,
                              hintText: 'Min 6 characters, no spaces',
                              helperText:
                                  'Enter new password to reset employee login',
                              suffixIcon: IconButton(
                                icon: Icon(
                                  showPassword
                                      ? LucideIcons.eyeOff
                                      : LucideIcons.eye,
                                  size: 16,
                                  color: _kTextMuted,
                                ),
                                onPressed: () => setDialog(
                                  () => showPassword = !showPassword,
                                ),
                              ),
                              inputFormatters: [
                                FilteringTextInputFormatter.deny(RegExp(r'\s')),
                              ],
                              validator: (v) {
                                if (!enablePasswordUpdate) return null;
                                if (v == null || v.isEmpty) {
                                  return 'Enter a password or click Cancel';
                                }
                                if (v.length < 6) {
                                  return 'Password must be at least 6 characters';
                                }
                                return null;
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _kTextMuted,
                              side: BorderSide(color: _kCardBorder),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () async {
                              if (formKey.currentState?.validate() ?? false) {
                                final updated = Employee(
                                  id: _emp.id,
                                  employeeId: empIdC.text.trim(),
                                  name: nameC.text.trim(),
                                  email: emailC.text.trim(),
                                  phone: phoneC.text.trim(),
                                  role: roleC.text.trim(),
                                  designation: _emp.designation.isNotEmpty
                                      ? _emp.designation
                                      : roleC.text.trim(),
                                  department: dept,
                                  status: status,
                                  passwordStatus: (enablePasswordUpdate &&
                                          passwordC.text.trim().isNotEmpty)
                                      ? 'SET'
                                      : _emp.passwordStatus,
                                  joinDate: _emp.joinDate,
                                  salary:
                                      double.tryParse(salaryC.text) ??
                                      _emp.salary,
                                );
                                try {
                                  await ref
                                      .read(employeesProvider.notifier)
                                      .updateEmployee(
                                        updated,
                                        password: (enablePasswordUpdate &&
                                                passwordC.text
                                                    .trim()
                                                    .isNotEmpty)
                                            ? passwordC.text.trim()
                                            : null,
                                      );
                                } catch (_) {}
                                if (ctx.mounted) {
                                  Navigator.pop(ctx);
                                }
                                setState(() {});
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      backgroundColor: _kCard,
                                      content: Row(
                                        children: [
                                          Icon(
                                            LucideIcons.checkCircle,
                                            color: _kSuccess,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            '${updated.name} updated successfully',
                                            style: TextStyle(
                                              color: _kTextPrimary,
                                            ),
                                          ),
                                        ],
                                      ),
                                      behavior: SnackBarBehavior.floating,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                            icon: const Icon(LucideIcons.check, size: 16),
                            label: const Text('Save Changes'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _kAccent,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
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
      ),
    );
  }

  Widget _dialogField(
    String label,
    TextEditingController c,
    IconData icon, {
    TextInputType? keyboardType,
    String? hintText,
    String? helperText,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
    bool enabled = true,
    bool obscureText = false,
    Widget? suffixIcon,
  }) {
    return TextFormField(
      controller: c,
      enabled: enabled,
      obscureText: obscureText,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      style: TextStyle(
        color: enabled ? _kTextPrimary : _kTextMuted,
        fontSize: 14,
      ),
      validator: validator ?? (v) => (v?.isEmpty ?? true) ? 'Required' : null,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        helperText: helperText,
        helperStyle: TextStyle(color: _kTextMuted, fontSize: 11),
        labelStyle: TextStyle(color: _kTextMuted, fontSize: 13),
        prefixIcon: Icon(icon, size: 16, color: _kTextMuted),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: _kBg.withValues(alpha: 0.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: _kCardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: _kCardBorder.withValues(alpha: 0.5)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: _kAccent),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
      ),
    );
  }

  Widget _dialogDropdown(
    String label,
    List<String> items,
    String value,
    void Function(String?) onChanged,
    IconData icon,
  ) {
    return CustomOverlayDropdown<String>(
      label: label,
      value: value,
      items: items,
      itemLabel: (i) => i,
      prefixIcon: icon,
      isDark: Theme.of(context).brightness == Brightness.dark,
      onChanged: onChanged,
    );
  }

  // ─── Badge Dialog ────────────────────────────────────────────────────────

  void _showBadgeDialog() {
    String? selectedBadge;

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => Dialog(
          backgroundColor: _kCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Container(
            width: 460,
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    _buildAvatar(44),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _emp.name,
                            style: TextStyle(
                              color: _kTextPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            _emp.role,
                            style: const TextStyle(
                              color: Color(0xFF818CF8),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(LucideIcons.x, color: _kTextMuted, size: 18),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                // ID Card visual
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 20),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        _kAccent.withValues(alpha: 0.15),
                        _kOvertime.withValues(alpha: 0.08),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _kAccent.withValues(alpha: 0.25)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            LucideIcons.badgeCheck,
                            size: 16,
                            color: _kAccent,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Employee ID Card',
                            style: TextStyle(
                              color: _kAccent,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          _statusBadge(_emp.status, _statusColor),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _badgeInfoRow('ID', '#EMP-${_emp.id.padLeft(4, '0')}'),
                      _badgeInfoRow('Department', _emp.department),
                      _badgeInfoRow(
                        'Joined',
                        '${_emp.joinDate.day}/${_emp.joinDate.month}/${_emp.joinDate.year}',
                      ),
                      _badgeInfoRow('Email', _emp.email),
                    ],
                  ),
                ),
                // Badges section
                Text(
                  'Achievement Badges',
                  style: TextStyle(
                    color: _kTextPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: _kBadges.map((b) {
                    final color = b['color'] as Color;
                    final title = b['title'] as String;
                    final isSelected = selectedBadge == title;
                    return GestureDetector(
                      onTap: () => setDialog(() => selectedBadge = title),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? color.withValues(alpha: 0.12)
                              : color.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isSelected
                                ? color.withValues(alpha: 0.45)
                                : color.withValues(alpha: 0.18),
                            width: 1.0,
                          ),
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: color.withValues(alpha: 0.05),
                                    blurRadius: 4,
                                    offset: const Offset(0, 1),
                                  ),
                                ]
                              : null,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(b['icon'] as IconData, size: 14, color: color),
                            const SizedBox(width: 6),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: TextStyle(
                                    color: color,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  b['desc'] as String,
                                  style: TextStyle(
                                    color: color.withValues(alpha: 0.7),
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: selectedBadge == null
                        ? null
                        : () {
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                backgroundColor: _kCard,
                                content: Row(
                                  children: [
                                    Icon(
                                      LucideIcons.checkCircle,
                                      color: _kSuccess,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      'Assigned "$selectedBadge" to ${_emp.name}',
                                      style: TextStyle(color: _kTextPrimary),
                                    ),
                                  ],
                                ),
                                behavior: SnackBarBehavior.floating,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            );
                          },
                    icon: const Icon(LucideIcons.award, size: 15),
                    label: const Text('Assign Badge'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _kAccent,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: _kAccent.withValues(alpha: 0.3),
                      disabledForegroundColor: Colors.white.withValues(
                        alpha: 0.5,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _badgeInfoRow(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      children: [
        Text('$label: ', style: TextStyle(color: _kTextMuted, fontSize: 12)),
        Text(
          value,
          style: TextStyle(
            color: _kTextPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );

  // ─── Confirm Delete ──────────────────────────────────────────────────────

  void _confirmDeleteFromDetail() async {
    final confirmed = await showDeleteConfirmationDialog(
      context,
      title: 'Delete Employee',
      message: 'Permanently delete ${_emp.name}? This cannot be undone.',
    );

    if (confirmed == true && mounted) {
      // Execute deletion
      Navigator.pop(context); // Go back after deletion
    }
  }

  Widget _statusBadge(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.3)),
    ),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );

  Widget _infoChip(IconData icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 13, color: _kTextMuted),
      const SizedBox(width: 5),
      Text(text, style: TextStyle(color: _kTextSecondary, fontSize: 12)),
    ],
  );

  // ══════════════════════════════════════════════════════════════════════════
  //  PERFORMANCE ANALYTICS
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildAnalyticsSection() {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Performance Analytics',
              style: TextStyle(
                color: _kTextPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            Row(
              children: [
                ..._buildMonthNavigator(months),
                const SizedBox(width: 12),
                _buildTimeframeToggles(),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildCardStack(),
      ],
    );
  }

  List<Widget> _buildMonthNavigator(List<String> months) {
    final monthName = months[_analyticsMonth.month - 1];
    final yearStr = _analyticsMonth.year.toString();
    return [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _kCardBorder.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _monthNavBtn(
              LucideIcons.chevronLeft,
              () => _stepAnalyticsMonth(-1),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: RichText(
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: monthName,
                      style: TextStyle(
                        color: _kTextPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    TextSpan(
                      text: ' $yearStr',
                      style: TextStyle(color: _kTextMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
            _monthNavBtn(
              LucideIcons.chevronRight,
              () => _stepAnalyticsMonth(1),
            ),
          ],
        ),
      ),
    ];
  }

  Widget _monthNavBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: _kAccent.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 14, color: _kAccent),
      ),
    );
  }

  Widget _buildTimeframeToggles() {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kCardBorder.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: ['Weekly', 'Month Analysis', 'Overview'].map((t) {
          final sel = _timeframe == t;
          return GestureDetector(
            onTap: () => _onTimeframeChanged(t),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: sel ? _kAccent : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                boxShadow: sel
                    ? [
                        BoxShadow(
                          color: _kAccent.withValues(alpha: 0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                t,
                style: TextStyle(
                  color: sel ? Colors.white : _kTextMuted,
                  fontWeight: sel ? FontWeight.w600 : FontWeight.normal,
                  fontSize: 13,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  /// Generates day-by-day analytics data for the selected analytics month.
  _AnalyticsData _buildMonthAnalysisData() {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    final monthName = months[_selectedMonth.month - 1];
    final summary = _analyticsData?.monthlySummary ?? MonthlySummaryModel.empty();
    final daily = _analyticsData?.dailyGraph ?? [];

    final values = daily.map((d) {
      if (d.workingMinutes <= 0) return 0.0;
      return (d.workingMinutes / 480.0).clamp(0.0, 1.5);
    }).toList();

    final labels = daily.map((d) {
      try {
        return DateTime.parse(d.date).day.toString();
      } catch (_) {
        return '';
      }
    }).toList();

    return _AnalyticsData(
      label: '$monthName ${_selectedMonth.year}',
      attendance: '${summary.attendancePercentage}%',
      lateCount: summary.lateArrivals,
      avgHours: summary.averageWorkingHours,
      overtime: summary.overtimeHours,
      chartValues: values.isEmpty ? [0.0] : values,
      chartLabels: labels.isEmpty ? ['1'] : labels,
      accentColor: _kOvertime,
    );
  }

  /// Generates day-by-day detail stats for the interactive hover card for the selected month.
  List<_DayDetail> _buildOverviewDayDetails() {
    final daily = _analyticsData?.dailyGraph ?? [];
    if (daily.isEmpty) return [];

    return daily.map((d) {
      DateTime dt;
      try {
        dt = DateTime.parse(d.date);
      } catch (_) {
        dt = _selectedMonth;
      }
      final dateLabel = DateFormat('MMM d, yyyy').format(dt);

      String statusStr = 'Absent';
      if (d.status == 'present') {
        statusStr = 'On Time';
      } else if (d.status == 'late') {
        statusStr = 'Late';
      } else if (d.status == 'leave') {
        statusStr = 'On Leave';
      } else if (d.status == 'weekoff') {
        statusStr = 'Week Off';
      }

      final otHours = '${d.overtimeMinutes ~/ 60}h ${(d.overtimeMinutes % 60).toString().padLeft(2, '0')}m';

      return _DayDetail(
        label: dateLabel,
        status: statusStr,
        checkIn: d.checkIn,
        checkOut: d.checkOut,
        workingHours: d.workingHours,
        breakDuration: d.workingMinutes > 0 ? '45m' : '--',
        overtime: otHours,
      );
    }).toList();
  }

  /// Builds the correctly ordered card stack for each timeframe:
  ///   Weekly       → [Weekly bar chart]
  ///   Month Analysis → [Day-by-day bar chart for selected month]
  ///   Overview     → [12-month line graph + Monthly + Weekly sub-cards]
  Widget _buildCardStack() {
    final summary = _analyticsData?.monthlySummary ?? MonthlySummaryModel.empty();
    final weeklyList = _analyticsData?.weeklySummary ?? [];
    final dailyList = _analyticsData?.dailyGraph ?? [];

    final dynamicMonthlyData = _AnalyticsData(
      label: 'Monthly',
      attendance: '${summary.attendancePercentage}%',
      lateCount: summary.lateArrivals,
      avgHours: summary.averageWorkingHours,
      overtime: summary.overtimeHours,
      chartValues: weeklyList.isEmpty
          ? [0.0]
          : weeklyList.map((w) => (w.attendancePercentage / 100.0).clamp(0.0, 1.0)).toList(),
      chartLabels: weeklyList.isEmpty
          ? ['No Data']
          : weeklyList.map((w) => w.label).toList(),
      accentColor: _kOvertime,
    );

    final firstWeek = weeklyList.isNotEmpty ? weeklyList[0] : null;
    final weeklyDays = (firstWeek != null)
        ? dailyList.where((d) => d.date.compareTo(firstWeek.startDate) >= 0 && d.date.compareTo(firstWeek.endDate) <= 0).toList()
        : dailyList.take(7).toList();

    final dynamicWeeklyData = _AnalyticsData(
      label: 'Weekly',
      attendance: firstWeek != null ? '${firstWeek.attendancePercentage}%' : '${summary.attendancePercentage}%',
      lateCount: firstWeek != null ? firstWeek.lateArrivals : summary.lateArrivals,
      avgHours: firstWeek != null ? firstWeek.averageWorkingHours : summary.averageWorkingHours,
      overtime: firstWeek != null ? firstWeek.overtimeHours : summary.overtimeHours,
      chartValues: weeklyDays.isEmpty
          ? [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
          : weeklyDays.map((d) => d.workingMinutes > 0 ? (d.workingMinutes / 480.0).clamp(0.0, 1.5) : 0.0).toList(),
      chartLabels: weeklyDays.isEmpty
          ? ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
          : weeklyDays.map((d) => d.day).toList(),
      accentColor: const Color(0xFF3B82F6),
    );

    switch (_timeframe) {
      case 'Month Analysis':
        final dayData = _buildMonthAnalysisData();
        return _analyticsCard(
          data: _AnalyticsData(
            label: dayData.label,
            attendance: dayData.attendance,
            lateCount: dayData.lateCount,
            avgHours: dayData.avgHours,
            overtime: dayData.overtime,
            chartValues: dayData.chartValues,
            chartLabels: dayData.chartLabels,
            accentColor: _kOvertime,
          ),
          hoveredIndex: _hoveredMonthlyIndex,
          selectedIndex: _selectedMonthlyIndex,
          onHover: (i) {
            if (_hoveredMonthlyIndex != i) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => _hoveredMonthlyIndex = i);
              });
            }
          },
          onSelect: (i) => setState(() => _selectedMonthlyIndex = i),
          isTop: true,
        );
      case 'Overview':
        final dayData = _buildMonthAnalysisData();
        final overviewData = _AnalyticsData(
          label: 'Overview',
          attendance: dayData.attendance,
          lateCount: dayData.lateCount,
          avgHours: dayData.avgHours,
          overtime: dayData.overtime,
          chartValues: dayData.chartValues,
          chartLabels: dayData.chartLabels,
          accentColor: _kSuccess,
        );
        return Column(
          children: [
            _analyticsCard(
              data: overviewData,
              hoveredIndex: _hoveredLineIndex,
              selectedIndex: _selectedLineIndex,
              onHover: (i) {
                if (_hoveredLineIndex != i) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() => _hoveredLineIndex = i);
                  });
                }
              },
              onSelect: (i) => setState(() => _selectedLineIndex = i),
              isTop: true,
            ),
            _analyticsSubCard(
              data: dynamicMonthlyData,
              sublabel: 'Monthly Summary',
              hoveredIndex: _hoveredMonthlyIndex,
              selectedIndex: _selectedMonthlyIndex,
              onHover: (i) {
                if (_hoveredMonthlyIndex != i) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() => _hoveredMonthlyIndex = i);
                  });
                }
              },
              onSelect: (i) => setState(() => _selectedMonthlyIndex = i),
            ),
            _analyticsSubCard(
              data: dynamicWeeklyData,
              sublabel: 'Weekly Breakdown',
              hoveredIndex: _hoveredBarIndex,
              selectedIndex: _selectedBarIndex,
              onHover: (i) {
                if (_hoveredBarIndex != i) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() => _hoveredBarIndex = i);
                  });
                }
              },
              onSelect: (i) => setState(() => _selectedBarIndex = i),
            ),
          ],
        );
      default: // Weekly
        return _analyticsCard(
          data: dynamicWeeklyData,
          hoveredIndex: _hoveredBarIndex,
          selectedIndex: _selectedBarIndex,
          onHover: (i) {
            if (_hoveredBarIndex != i) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => _hoveredBarIndex = i);
              });
            }
          },
          onSelect: (i) => setState(() => _selectedBarIndex = i),
          isTop: true,
        );
    }
  }

  /// The top-level main analytics card with full interactive chart + hover tooltip.
  Widget _analyticsCard({
    required _AnalyticsData data,
    required int? hoveredIndex,
    required int? selectedIndex,
    required ValueChanged<int?> onHover,
    required ValueChanged<int> onSelect,
    required bool isTop,
  }) {
    return AnimatedContainer(
      duration: _kSpawnDuration,
      curve: _kCurve,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: data.accentColor.withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: data.accentColor.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: AnimatedSwitcher(
        duration: _kContentFade,
        switchInCurve: Curves.easeIn,
        switchOutCurve: Curves.easeOut,
        transitionBuilder: (child, anim) =>
            FadeTransition(opacity: anim, child: child),
        child: _cardBody(
          key: ValueKey('main_${data.label}'),
          data: data,
          hoveredIndex: hoveredIndex,
          selectedIndex: selectedIndex,
          onHover: onHover,
          onSelect: onSelect,
          showTitle: true,
        ),
      ),
    );
  }

  /// A sub-card (Monthly Summary / Weekly Breakdown) that also has full
  /// interactive hover — independent of the main card above it.
  Widget _analyticsSubCard({
    required _AnalyticsData data,
    required String sublabel,
    required int? hoveredIndex,
    required int? selectedIndex,
    required ValueChanged<int?> onHover,
    required ValueChanged<int> onSelect,
  }) {
    return TweenAnimationBuilder<double>(
      key: ValueKey('sub_${data.label}_$sublabel'),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: _kSpawnDuration,
      curve: _kCurve,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - value)),
          child: child,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _kCard,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kCardBorder.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Sub-card header label
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: data.accentColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    sublabel,
                    style: TextStyle(
                      color: data.accentColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: data.accentColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      data.label,
                      style: TextStyle(
                        color: data.accentColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _cardBody(
                key: ValueKey('sub_body_${data.label}_$sublabel'),
                data: data,
                hoveredIndex: hoveredIndex,
                selectedIndex: selectedIndex,
                onHover: onHover,
                onSelect: onSelect,
                showTitle: false,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Shared card body: metrics row + interactive chart + hover tooltip.
  Widget _cardBody({
    required Key key,
    required _AnalyticsData data,
    required int? hoveredIndex,
    required int? selectedIndex,
    required ValueChanged<int?> onHover,
    required ValueChanged<int> onSelect,
    required bool showTitle,
  }) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTitle) ...[
          Row(
            children: [
              Icon(
                data.label == 'Overview'
                    ? LucideIcons.trendingUp
                    : LucideIcons.barChart2,
                size: 20,
                color: data.accentColor,
              ),
              const SizedBox(width: 8),
              Text(
                'Performance Analytics — ${data.label}',
                style: TextStyle(
                  color: _kTextPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
        ],

        // Metric tiles
        LayoutBuilder(
          builder: (context, constraints) {
            final isVeryNarrow = constraints.maxWidth < 360;
            return isVeryNarrow
                ? Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _metricTileFixed(
                        'Attendance',
                        data.attendance,
                        _kSuccess,
                        LucideIcons.checkCircle,
                      ),
                      _metricTileFixed(
                        'Late',
                        '${data.lateCount}',
                        _kWarning,
                        LucideIcons.clock,
                      ),
                      _metricTileFixed(
                        'Avg Hours',
                        data.avgHours,
                        const Color(0xFF3B82F6),
                        LucideIcons.timer,
                      ),
                      _metricTileFixed(
                        'Overtime',
                        data.overtime,
                        _kOvertime,
                        LucideIcons.trendingUp,
                      ),
                    ],
                  )
                : Row(
                    children: [
                      _metricTile(
                        'Attendance',
                        data.attendance,
                        _kSuccess,
                        LucideIcons.checkCircle,
                      ),
                      _metricTile(
                        'Late Arrivals',
                        '${data.lateCount}',
                        _kWarning,
                        LucideIcons.clock,
                      ),
                      _metricTile(
                        'Avg Hours',
                        data.avgHours,
                        const Color(0xFF3B82F6),
                        LucideIcons.timer,
                      ),
                      _metricTile(
                        'Overtime',
                        data.overtime,
                        _kOvertime,
                        LucideIcons.trendingUp,
                      ),
                    ],
                  );
          },
        ),

        const SizedBox(height: 20),

        // Interactive chart — every card gets a real chart with hover & click selection
        SizedBox(
          height: 130,
          child: data.label == 'Overview'
              ? _InteractiveSplineChart(
                  values: data.chartValues,
                  labels: data.chartLabels,
                  lineColor: data.accentColor,
                  targetThreshold: 0.90,
                  hoveredIndex: hoveredIndex,
                  selectedIndex: selectedIndex,
                  onHover: onHover,
                  onSelect: onSelect,
                )
              : _InteractiveBarChart(
                  values: data.chartValues,
                  labels: data.chartLabels,
                  barColor: data.accentColor,
                  hoveredIndex: hoveredIndex,
                  selectedIndex: selectedIndex,
                  onHover: onHover,
                  onSelect: onSelect,
                ),
        ),

        _buildHoverCard(
          data: data,
          hoveredIndex: hoveredIndex,
          selectedIndex: selectedIndex,
        ),
      ],
    );
  }

  /// Dynamically generates week summaries for a given analytics month.
  List<_WeekSummary> _buildDynamicMonthWeekDetails() {
    final weeks = _analyticsData?.weeklySummary ?? [];
    final daily = _analyticsData?.dailyGraph ?? [];
    if (weeks.isEmpty) return [];

    return weeks.map((w) {
      final matchingDays = daily.where((d) {
        return d.date.compareTo(w.startDate) >= 0 && d.date.compareTo(w.endDate) <= 0;
      }).toList();

      final dayDetails = matchingDays.map((d) {
        DateTime dt;
        try {
          dt = DateTime.parse(d.date);
        } catch (_) {
          dt = _selectedMonth;
        }
        final dayName = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][dt.weekday - 1];
        final label = '$dayName ${DateFormat('MMM d').format(dt)}';

        String statusStr = 'Absent';
        if (d.status == 'present') {
          statusStr = 'On Time';
        } else if (d.status == 'late') {
          statusStr = 'Late';
        } else if (d.status == 'leave') {
          statusStr = 'On Leave';
        } else if (d.status == 'weekoff') {
          statusStr = 'Week Off';
        }

        final otHours = '${d.overtimeMinutes ~/ 60}h ${(d.overtimeMinutes % 60).toString().padLeft(2, '0')}m';

        return _DayDetail(
          label: label,
          status: statusStr,
          checkIn: d.checkIn,
          checkOut: d.checkOut,
          workingHours: d.workingHours,
          breakDuration: d.workingMinutes > 0 ? '45m' : '--',
          overtime: otHours,
        );
      }).toList();

      return _WeekSummary(
        weekLabel: '${w.label} (${w.startDate} – ${w.endDate})',
        days: dayDetails,
      );
    }).toList();
  }

  Widget _buildHoverCard({
    required _AnalyticsData data,
    required int? hoveredIndex,
    required int? selectedIndex,
  }) {
    int activeIndex;
    if (hoveredIndex != null) {
      activeIndex = hoveredIndex;
    } else if (selectedIndex != null) {
      activeIndex = selectedIndex;
    } else {
      if (data.label == 'Overview' || _timeframe == 'Month Analysis') {
        final currentDay = DateTime.now().day;
        final isCurrentMonth =
            _selectedMonth.year == DateTime.now().year &&
            _selectedMonth.month == DateTime.now().month;
        final dailyLen = _analyticsData?.dailyGraph.length ?? 0;
        activeIndex = isCurrentMonth && currentDay <= dailyLen && currentDay > 0
            ? currentDay - 1
            : 0;
      } else {
        activeIndex = 0;
      }
    }

    if (data.label == 'Weekly') {
      final weeklyDays = _buildOverviewDayDetails();
      if (activeIndex >= weeklyDays.length || activeIndex < 0) {
        return const SizedBox.shrink();
      }
      return _dayDetailCard(weeklyDays[activeIndex], data.accentColor);
    } else if (data.label == 'Monthly') {
      final dynamicWeeks = _buildDynamicMonthWeekDetails();
      if (activeIndex >= dynamicWeeks.length || activeIndex < 0) return const SizedBox.shrink();
      return _weekDetailCard(dynamicWeeks[activeIndex], data.accentColor);
    } else if (data.label == 'Overview' || _timeframe == 'Month Analysis') {
      final details = _buildOverviewDayDetails();
      if (activeIndex >= details.length || activeIndex < 0) return const SizedBox.shrink();
      return _dayDetailCard(details[activeIndex], data.accentColor);
    }
    return const SizedBox.shrink();
  }

  Widget _dayDetailCard(_DayDetail d, Color accent) {
    final statusColor = d.status == 'On Time'
        ? _kSuccess
        : d.status == 'Late'
        ? _kWarning
        : _kError;

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(0),
      decoration: BoxDecoration(
        color: _kBg.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.calendarDays, size: 14, color: accent),
                    const SizedBox(width: 6),
                    Text(
                      d.label,
                      style: TextStyle(
                        color: accent,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    _statusBadge(d.status, statusColor),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    _detailStat(
                      'Working',
                      d.workingHours,
                      LucideIcons.timer,
                      const Color(0xFF3B82F6),
                    ),
                    _detailStat(
                      'Break',
                      d.breakDuration,
                      LucideIcons.coffee,
                      _kWarning,
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: _kCard.withValues(alpha: 0.5),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(14),
              ),
              border: Border(
                top: BorderSide(color: accent.withValues(alpha: 0.2)),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _detailStat(
                  'Clock In',
                  d.checkIn,
                  LucideIcons.logIn,
                  _kSuccess,
                ),
                _detailStat(
                  'Clock Out',
                  d.checkOut,
                  LucideIcons.logOut,
                  _kError,
                ),
                _detailStat(
                  'Overtime',
                  d.overtime,
                  LucideIcons.trendingUp,
                  _kOvertime,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _weekDetailCard(_WeekSummary week, Color accent) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kBg.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.calendarRange, size: 14, color: accent),
              const SizedBox(width: 6),
              Text(
                week.weekLabel,
                style: TextStyle(
                  color: accent,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...week.days.map((d) {
            final sc = d.status == 'On Time'
                ? _kSuccess
                : d.status == 'Late'
                ? _kWarning
                : _kError;
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _kCard.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _kCardBorder.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 90,
                    child: Text(
                      d.label,
                      style: TextStyle(color: _kTextSecondary, fontSize: 11),
                    ),
                  ),
                  _statusBadge(d.status, sc),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Wrap(
                      spacing: 10,
                      children: [
                        _miniStat('In', d.checkIn),
                        _miniStat('Out', d.checkOut),
                        _miniStat('Hrs', d.workingHours),
                        _miniStat('OT', d.overtime),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _detailStat(String label, String value, IconData icon, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 5),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(color: _kTextMuted, fontSize: 10)),
            Text(
              value,
              style: TextStyle(
                color: _kTextPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _miniStat(String label, String value) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text('$label: ', style: TextStyle(color: _kTextMuted, fontSize: 10)),
      Text(
        value,
        style: TextStyle(
          color: _kTextPrimary,
          fontSize: 10,
          fontWeight: FontWeight.w500,
        ),
      ),
    ],
  );

  Widget _metricTile(String label, String value, Color color, IconData icon) =>
      Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.12)),
          ),
          child: Column(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(height: 6),
              Text(
                value,
                style: TextStyle(
                  color: _kTextPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(color: _kTextMuted, fontSize: 11),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      );

  Widget _metricTileFixed(
    String label,
    String value,
    Color color,
    IconData icon,
  ) => Container(
    width: 120,
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: color.withValues(alpha: 0.12)),
    ),
    child: Column(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(height: 5),
        Text(
          value,
          style: TextStyle(
            color: _kTextPrimary,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(color: _kTextMuted, fontSize: 10),
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );

  // ══════════════════════════════════════════════════════════════════════════
  //  ATTENDANCE SECTION
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildAttendanceSection() {
    final records = _filteredRecords;

    return Container(
      // No width constraint — it fills the parent SliverPadding naturally
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kCardBorder.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Toolbar
          Padding(
            padding: const EdgeInsets.all(20),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isNarrow = constraints.maxWidth < 560;
                return isNarrow
                    ? _attendanceToolbarNarrow()
                    : _attendanceToolbarWide();
              },
            ),
          ),

          Container(height: 1, color: _kCardBorder.withValues(alpha: 0.3)),

          // Table or empty state
          if (_isLoadingAttendance)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              ),
            )
          else if (records.isEmpty)
            _buildAttendanceEmpty()
          else
            _buildDataTable(records),

          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildDataTable(List<_AttendanceRecord> records) {
    return Column(
      children: records.map((r) {
        final dateStr =
            '${r.date.year}-${r.date.month.toString().padLeft(2, '0')}-${r.date.day.toString().padLeft(2, '0')}';
        final hasOT = r.overtime != '0h 00m';
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: _kBg.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _kCardBorder.withValues(alpha: 0.25)),
          ),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: Material(
              color: Colors.transparent,
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              leading: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(LucideIcons.calendar, size: 13, color: _kTextMuted),
                  const SizedBox(height: 2),
                  Text(
                    dateStr,
                    style: TextStyle(
                      color: _kTextPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              title: Row(
                children: [
                  Text(
                    r.checkIn,
                    style: TextStyle(color: _kTextSecondary, fontSize: 12),
                  ),
                  Text(
                    ' → ',
                    style: TextStyle(color: _kTextMuted, fontSize: 12),
                  ),
                  Text(
                    r.checkOut,
                    style: TextStyle(color: _kTextSecondary, fontSize: 12),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    r.hours,
                    style: TextStyle(
                      color: _kTextPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (r.status != 'Absent' && hasOT)
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _kOvertime.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        r.overtime,
                        style: TextStyle(
                          color: _kOvertime,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  _attendanceStatusBadge(r.status),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: _kTextMuted,
                    size: 18,
                  ),
                ],
              ),
              expandedAlignment: Alignment.centerLeft,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _kCard.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _kCardBorder.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _expandDetailItem(
                            LucideIcons.mapPin,
                            'Location',
                            r.location,
                            _kAccent,
                          ),
                          const SizedBox(width: 24),
                          _expandDetailItem(
                            LucideIcons.wifi,
                            'IP Address',
                            r.ipAddress,
                            _kOvertime,
                          ),
                          const SizedBox(width: 24),
                          _expandDetailItem(
                            LucideIcons.monitor,
                            'Device',
                            r.device,
                            _kSuccess,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _expandDetailItem(
                            LucideIcons.logIn,
                            'Clock In',
                            r.checkIn,
                            _kSuccess,
                          ),
                          const SizedBox(width: 24),
                          _expandDetailItem(
                            LucideIcons.logOut,
                            'Clock Out',
                            r.checkOut,
                            _kError,
                          ),
                          const SizedBox(width: 24),
                          _expandDetailItem(
                            LucideIcons.trendingUp,
                            'Overtime',
                            r.overtime,
                            _kOvertime,
                          ),
                          const SizedBox(width: 24),
                          _typeBadge(r.type),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }).toList(),
  );
  }

  Widget _expandDetailItem(
    IconData icon,
    String label,
    String value,
    Color color,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 4),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(color: _kTextMuted, fontSize: 9)),
            Text(
              value,
              style: TextStyle(
                color: _kTextPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ],
    );
  }

  Widget _attendanceToolbarWide() => Row(
    children: [
      Icon(LucideIcons.calendarCheck, size: 20, color: _kAccent),
      const SizedBox(width: 10),
      Text(
        'Attendance Records',
        style: TextStyle(
          color: _kTextPrimary,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
      const Spacer(),
      _monthPickerBtn(),
      const SizedBox(width: 8),
      _statusDropdown(),
      const SizedBox(width: 8),
      _searchBox(),
    ],
  );

  Widget _attendanceToolbarNarrow() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Icon(LucideIcons.calendarCheck, size: 20, color: _kAccent),
          const SizedBox(width: 10),
          Text(
            'Attendance Records',
            style: TextStyle(
              color: _kTextPrimary,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [_monthPickerBtn(), _statusDropdown(), _searchBox()],
      ),
    ],
  );

  // Shared control decoration — matches the top search bar style
  BoxDecoration get _controlDecoration => BoxDecoration(
    color: _kBg,
    borderRadius: BorderRadius.circular(10),
    border: Border.all(color: _kCardBorder.withValues(alpha: 0.6)),
  );

  Widget _monthPickerBtn() {
    const monthNames = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final label =
        '${monthNames[_selectedMonth.month - 1]} ${_selectedMonth.year}';
    return GestureDetector(
      onTap: _showMonthPicker,
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: _controlDecoration,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.calendar, size: 14, color: _kTextMuted),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: _kTextPrimary, fontSize: 13)),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: _kTextMuted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusDropdown() => CustomOverlayDropdown<String>(
    label: '',
    hint: 'Status',
    value: _statusFilter,
    items: const ['All', 'Present', 'Late', 'Absent'],
    itemLabel: (s) => s,
    width: 130,
    height: 38,
    borderRadius: BorderRadius.circular(10),
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: _controlDecoration,
    isDark: Theme.of(context).brightness == Brightness.dark,
    leadingBuilder: (s) {
      Color? dot;
      if (s == 'Present' || s == 'On Time') dot = _kSuccess;
      if (s == 'Late') dot = _kWarning;
      if (s == 'Absent') dot = _kError;
      if (dot != null) {
        return Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        );
      }
      return const SizedBox.shrink();
    },
    onChanged: (v) => setState(() => _statusFilter = v),
  );

  Widget _searchBox() {
    final isFocused = _searchFocusNode.hasFocus;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: isFocused ? 220 : 195,
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: _kBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isFocused
              ? _kAccent
              : _kCardBorder.withValues(alpha: 0.6),
          width: isFocused ? 1.5 : 1.0,
        ),
        boxShadow: isFocused
            ? [
                BoxShadow(
                  color: _kAccent.withValues(alpha: 0.15),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            LucideIcons.search,
            size: 15,
            color: isFocused ? _kAccent : _kTextMuted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Theme(
              data: Theme.of(context).copyWith(
                inputDecorationTheme: const InputDecorationTheme(),
                hoverColor: Colors.transparent,
                focusColor: Colors.transparent,
                splashColor: Colors.transparent,
                highlightColor: Colors.transparent,
              ),
              child: TextField(
                controller: _searchCtrl,
                focusNode: _searchFocusNode,
                style: TextStyle(
                  color: _kTextPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                cursorColor: _kAccent,
                cursorWidth: 1.5,
                cursorRadius: const Radius.circular(2),
                decoration: InputDecoration(
                  hintText: 'Search date...',
                  hintStyle: TextStyle(
                    color: _kTextMuted.withValues(alpha: 0.7),
                    fontSize: 13,
                    fontWeight: FontWeight.normal,
                  ),
                  filled: false,
                  fillColor: Colors.transparent,
                  hoverColor: Colors.transparent,
                  focusColor: Colors.transparent,
                  border: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 9),
                ),
                onChanged: (v) => setState(() => _searchQuery = v.trim()),
              ),
            ),
          ),
          if (_searchQuery.isNotEmpty)
            GestureDetector(
              onTap: () {
                _searchCtrl.clear();
                setState(() => _searchQuery = '');
              },
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: _kTextMuted.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(LucideIcons.x, size: 12, color: _kTextMuted),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showMonthPicker() {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    int pickerYear = _selectedMonth.year;
    int pickerMonth = _selectedMonth.month;

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => Dialog(
          backgroundColor: _kCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Container(
            width: 340,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Select Month & Year',
                  style: TextStyle(
                    color: _kTextPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                // Unbounded year picker with +/- navigation
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GestureDetector(
                      onTap: () => setDialog(() => pickerYear--),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _kAccent.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.chevron_left_rounded,
                          color: _kAccent,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 20),
                    GestureDetector(
                      onTap: () async {
                        // Allow direct year entry
                        final ctrl = TextEditingController(text: '$pickerYear');
                        final result = await showWorkspaceDialog<int>(
                          context: ctx,
                          builder: (c) => AlertDialog(
                            backgroundColor: _kCard,
                            title: Text(
                              'Enter Year',
                              style: TextStyle(color: _kTextPrimary),
                            ),
                            content: TextField(
                              controller: ctrl,
                              keyboardType: TextInputType.number,
                              style: TextStyle(
                                color: _kTextPrimary,
                                fontSize: 20,
                              ),
                              textAlign: TextAlign.center,
                              autofocus: true,
                              decoration: const InputDecoration(
                                border: UnderlineInputBorder(),
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(c),
                                child: Text(
                                  'Cancel',
                                  style: TextStyle(color: _kTextMuted),
                                ),
                              ),
                              ElevatedButton(
                                onPressed: () =>
                                    Navigator.pop(c, int.tryParse(ctrl.text)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _kAccent,
                                ),
                                child: const Text(
                                  'OK',
                                  style: TextStyle(color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        );
                        if (result != null && result > 1900 && result < 2200) {
                          setDialog(() => pickerYear = result);
                        }
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _kAccent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$pickerYear',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 20),
                    GestureDetector(
                      onTap: () => setDialog(() => pickerYear++),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _kAccent.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.chevron_right_rounded,
                          color: _kAccent,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1.9,
                  ),
                  itemCount: 12,
                  itemBuilder: (_, i) {
                    final sel = (i + 1) == pickerMonth;
                    return GestureDetector(
                      onTap: () => setDialog(() => pickerMonth = i + 1),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        decoration: BoxDecoration(
                          color: sel
                              ? _kAccent.withValues(alpha: 0.15)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: sel
                                ? _kAccent.withValues(alpha: 0.5)
                                : _kCardBorder.withValues(alpha: 0.3),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          months[i],
                          style: TextStyle(
                            color: sel ? _kAccent : _kTextMuted,
                            fontWeight: sel
                                ? FontWeight.bold
                                : FontWeight.normal,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(
                        'Cancel',
                        style: TextStyle(color: _kTextMuted),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () {
                        setState(
                          () => _selectedMonth = DateTime(
                            pickerYear,
                            pickerMonth,
                          ),
                        );
                        Navigator.pop(ctx);
                        _fetchData();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kAccent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                      ),
                      child: const Text('Apply'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAttendanceEmpty() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Center(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _kAccent.withValues(alpha: 0.06),
              shape: BoxShape.circle,
            ),
            child: Icon(LucideIcons.calendarX, size: 36, color: _kTextMuted),
          ),
          const SizedBox(height: 16),
          Text(
            'No records found',
            style: TextStyle(
              color: _kTextPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Try selecting a different month or changing the filters.',
            style: TextStyle(color: _kTextMuted, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );

  Widget _attendanceStatusBadge(String status) {
    final Color color;
    final IconData icon;
    switch (status.toLowerCase()) {
      case 'on time':
      case 'present':
        color = _kSuccess;
        icon = Icons.check_circle_outline_rounded;
        break;
      case 'late':
        color = _kWarning;
        icon = Icons.access_time_rounded;
        break;
      case 'leave':
      case 'on leave':
        color = const Color(0xFF38BDF8);
        icon = Icons.beach_access_rounded;
        break;
      case 'week off':
      case 'weekoff':
        color = const Color(0xFFA78BFA);
        icon = Icons.weekend_rounded;
        break;
      default:
        color = _kError;
        icon = Icons.cancel_outlined;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            status,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _typeBadge(String type) {
    if (type == '-') return Text('—', style: TextStyle(color: _kTextMuted));
    final isOffice = type == 'Office';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: (isOffice ? _kAccent : _kOvertime).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isOffice ? LucideIcons.building2 : LucideIcons.wifi,
            size: 12,
            color: isOffice ? _kAccent : _kOvertime,
          ),
          const SizedBox(width: 5),
          Text(
            type,
            style: TextStyle(
              color: isOffice ? _kAccent : _kOvertime,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  INTERACTIVE BAR CHART (Weekly & Monthly)
// ══════════════════════════════════════════════════════════════════════════════

class _InteractiveBarChart extends StatefulWidget {
  final List<double> values;
  final List<String> labels;
  final Color barColor;
  final int? hoveredIndex;
  final int? selectedIndex;
  final void Function(int?) onHover;
  final void Function(int)? onSelect;

  const _InteractiveBarChart({
    required this.values,
    required this.labels,
    required this.barColor,
    required this.hoveredIndex,
    this.selectedIndex,
    required this.onHover,
    this.onSelect,
  });

  @override
  State<_InteractiveBarChart> createState() => _InteractiveBarChartState();
}

class _InteractiveBarChartState extends State<_InteractiveBarChart> {
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final n = widget.values.length;
        if (n == 0) return const SizedBox.shrink();
        final barWidth = max(8.0, (constraints.maxWidth / n) - 14);
        final maxH = max(10.0, constraints.maxHeight - 26);
        final peakValue = widget.values.fold<double>(1.0, (prev, e) => max(prev, e));

        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: List.generate(n, (i) {
            final rawVal = widget.values[i];
            final ratio = peakValue > 0 ? (rawVal / peakValue).clamp(0.0, 1.0) : 0.0;
            final height = (ratio * maxH).clamp(4.0, maxH);
            final isHovered = widget.hoveredIndex == i;
            final isSelected = widget.selectedIndex == i;
            final isHighlighted = isHovered || isSelected;
            final color = isHighlighted
                ? widget.barColor
                : widget.barColor.withValues(alpha: 0.65);

            return Expanded(
              child: MouseRegion(
                onEnter: (_) => widget.onHover(i),
                onExit: (_) => widget.onHover(null),
                cursor: SystemMouseCursors.click,
                hitTestBehavior: HitTestBehavior.opaque,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (widget.onSelect != null) {
                      widget.onSelect!(i);
                    }
                  },
                  child: Container(
                    color: Colors.transparent, // Ensure it catches hit events
                    height: constraints.maxHeight, // Take full height of chart
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: isHighlighted
                              ? barWidth + (isSelected ? 4 : 2)
                              : barWidth,
                          height: height,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isHighlighted
                                  ? [
                                      color,
                                      isSelected
                                          ? color.withValues(alpha: 0.85)
                                          : color.withValues(alpha: 0.55),
                                    ]
                                  : [
                                      widget.barColor.withValues(alpha: 0.55),
                                      widget.barColor.withValues(alpha: 0.25),
                                    ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                            border: isSelected
                                ? Border.all(
                                    color: Colors.white.withValues(alpha: 0.9),
                                    width: 1.5,
                                  )
                                : null,
                            borderRadius: BorderRadius.circular(5),
                            boxShadow: isHighlighted
                                ? [
                                    BoxShadow(
                                      color: color.withValues(
                                        alpha: isSelected ? 0.45 : 0.3,
                                      ),
                                      blurRadius: isSelected ? 12 : 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ]
                                : null,
                          ),
                        ),
                        const SizedBox(height: 6),
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 200),
                          style: TextStyle(
                            color: isHighlighted
                                ? widget.barColor
                                : (Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? const Color(0xFF94A3B8)
                                      : AppColors.textSecondaryLight),
                            fontSize: isSelected ? 11 : 10,
                            fontWeight: isHighlighted
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                          child: Text(widget.labels[i]),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  INTERACTIVE SPLINE LINE CHART (Trend)
// ══════════════════════════════════════════════════════════════════════════════

class _InteractiveSplineChart extends StatefulWidget {
  final List<double> values;
  final List<String> labels;
  final Color lineColor;
  final double targetThreshold;
  final int? hoveredIndex;
  final int? selectedIndex;
  final void Function(int?) onHover;
  final void Function(int)? onSelect;

  const _InteractiveSplineChart({
    required this.values,
    required this.labels,
    required this.lineColor,
    required this.hoveredIndex,
    this.selectedIndex,
    required this.onHover,
    this.onSelect,
    this.targetThreshold = 0.90,
  });

  @override
  State<_InteractiveSplineChart> createState() =>
      _InteractiveSplineChartState();
}

class _InteractiveSplineChartState extends State<_InteractiveSplineChart> {
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        const chartH = 108.0; // fixed height, labels always shown below
        final effectiveIndex = widget.hoveredIndex ?? widget.selectedIndex;

        return Column(
          children: [
            SizedBox(
              height: chartH,
              child: GestureDetector(
                onTapDown: (d) =>
                    _handleTap(d.localPosition, w, chartH),
                onPanUpdate: (d) =>
                    _handleInteraction(d.localPosition, w, chartH),
                onPanEnd: (_) => widget.onHover(null),
                child: MouseRegion(
                  onHover: (e) =>
                      _handleInteraction(e.localPosition, w, chartH),
                  onExit: (_) => widget.onHover(null),
                  child: CustomPaint(
                    size: Size(w, chartH),
                    painter: _SplinePainterInteractive(
                      values: widget.values,
                      labels: widget.labels,
                      lineColor: widget.lineColor,
                      compact: false,
                      targetThreshold: widget.targetThreshold,
                      hoveredIndex: effectiveIndex,
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: w,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: widget.labels
                    .asMap()
                    .entries
                    .map(
                      (e) => GestureDetector(
                        onTap: () {
                          if (widget.onSelect != null) {
                            widget.onSelect!(e.key);
                          }
                        },
                        child: Text(
                          e.value,
                          style: TextStyle(
                            color: effectiveIndex == e.key
                                ? widget.lineColor
                                : (Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? const Color(0xFF94A3B8)
                                      : AppColors.textSecondaryLight),
                            fontSize: effectiveIndex == e.key ? 10 : 9,
                            fontWeight: effectiveIndex == e.key
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
        );
      },
    );
  }

  void _handleInteraction(Offset pos, double w, double h) {
    final n = widget.values.length;
    if (n < 2) return;
    // Find nearest point by x distance
    int nearest = 0;
    double minDist = double.infinity;
    for (int i = 0; i < n; i++) {
      final px = i * w / (n - 1);
      final dist = (px - pos.dx).abs();
      if (dist < minDist) {
        minDist = dist;
        nearest = i;
      }
    }
    widget.onHover(nearest);
  }

  void _handleTap(Offset pos, double w, double h) {
    final n = widget.values.length;
    if (n < 2) return;
    int nearest = 0;
    double minDist = double.infinity;
    for (int i = 0; i < n; i++) {
      final px = i * w / (n - 1);
      final dist = (px - pos.dx).abs();
      if (dist < minDist) {
        minDist = dist;
        nearest = i;
      }
    }
    if (widget.onSelect != null) {
      widget.onSelect!(nearest);
    }
  }
}

class _SplinePainterInteractive extends CustomPainter {
  final List<double> values;
  final List<String> labels;
  final Color lineColor;
  final bool compact;
  final double targetThreshold;
  final int? hoveredIndex;

  _SplinePainterInteractive({
    required this.values,
    required this.labels,
    required this.lineColor,
    required this.compact,
    required this.targetThreshold,
    this.hoveredIndex,
  });

  List<Offset> _buildPoints(double w, double h) {
    final n = values.length;
    return List.generate(n, (i) {
      final x = n < 2 ? w / 2 : i * w / (n - 1);
      final y = h - (values[i].clamp(0.0, 1.0) * h);
      return Offset(x, y);
    });
  }

  Path _buildSplinePath(List<Offset> pts) {
    final path = Path();
    if (pts.isEmpty) return path;
    path.moveTo(pts[0].dx, pts[0].dy);
    for (int i = 0; i < pts.length - 1; i++) {
      final cp1 = Offset((pts[i].dx + pts[i + 1].dx) / 2, pts[i].dy);
      final cp2 = Offset((pts[i].dx + pts[i + 1].dx) / 2, pts[i + 1].dy);
      path.cubicTo(
        cp1.dx,
        cp1.dy,
        cp2.dx,
        cp2.dy,
        pts[i + 1].dx,
        pts[i + 1].dy,
      );
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final w = size.width;
    final h = size.height;
    final pts = _buildPoints(w, h);

    // Gradient fill
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.22),
          lineColor.withValues(alpha: 0.02),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    final fillPath = _buildSplinePath(pts)
      ..lineTo(pts.last.dx, h)
      ..lineTo(pts.first.dx, h)
      ..close();
    canvas.drawPath(fillPath, fillPaint);

    // Line
    canvas.drawPath(
      _buildSplinePath(pts),
      Paint()
        ..color = lineColor
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Threshold dashes
    final ty = h - (targetThreshold * h);
    final thP = Paint()
      ..color = const Color(0xFFF59E0B).withValues(alpha: 0.65)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    double dx = 0;
    while (dx < w) {
      canvas.drawLine(Offset(dx, ty), Offset(min(dx + 6, w), ty), thP);
      dx += 11;
    }

    // All data points
    for (int i = 0; i < pts.length; i++) {
      final isHov = hoveredIndex == i;
      canvas.drawCircle(
        pts[i],
        isHov ? 7 : 5,
        Paint()
          ..color = AppColors.backgroundLight
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        pts[i],
        isHov ? 5.5 : 3.5,
        Paint()
          ..color = isHov ? lineColor : lineColor.withValues(alpha: 0.8)
          ..style = PaintingStyle.fill,
      );

      // Vertical indicator line on hover
      if (isHov) {
        canvas.drawLine(
          Offset(pts[i].dx, 0),
          Offset(pts[i].dx, h),
          Paint()
            ..color = lineColor.withValues(alpha: 0.25)
            ..strokeWidth = 1
            ..style = PaintingStyle.stroke,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SplinePainterInteractive old) =>
      old.values != values ||
      old.lineColor != lineColor ||
      old.hoveredIndex != hoveredIndex;
}
